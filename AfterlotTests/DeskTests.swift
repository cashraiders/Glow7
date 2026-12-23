import Foundation
import XCTest
@testable import Afterlot

/// Deterministic transport. The URLProtocol never reaches the network.
private final class DeskStub: URLProtocol, @unchecked Sendable {
    typealias Handler = (URLRequest) throws -> (Int, Data)
    private static let lock = NSLock()
    nonisolated(unsafe) private static var responses = [String: Handler]()

    static func register(_ host: String, handler: Handler?) {
        lock.withLock { responses[host] = handler }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        do {
            guard let url = request.url, let host = url.host,
                  let handler = Self.lock.withLock({ Self.responses[host] }) else {
                throw URLError(.badURL)
            }
            let (code, payload) = try handler(request)
            guard let result = HTTPURLResponse(url: url, statusCode: code, httpVersion: nil,
                                               headerFields: ["Content-Type": "application/json"]) else {
                throw URLError(.badServerResponse)
            }
            client?.urlProtocol(self, didReceive: result, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: payload)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

@MainActor final class DeskTests: XCTestCase {
    private struct Vector: Decodable {
        let ids: [String]
        let expected: [String]
        let km: Double
    }

    private func isolatedStore() throws -> UserDefaults {
        let name = "AfterlotTests.Desk." + UUID().uuidString
        let store = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        return store
    }

    private func client(_ handler: @escaping DeskStub.Handler) -> LotDeskClient {
        let host = UUID().uuidString.lowercased() + ".invalid"
        DeskStub.register(host, handler: handler)
        addTeardownBlock { DeskStub.register(host, handler: nil) }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DeskStub.self]
        return LotDeskClient(origin: "https://" + host, session: URLSession(configuration: config))
    }

    func testSharedRouteVectors() throws {
        let file = try XCTUnwrap(Bundle(for: DeskTests.self).url(forResource: "DeskRoutes", withExtension: "json"))
        let vectors = try JSONDecoder().decode([Vector].self, from: Data(contentsOf: file))
        let snapshot = try DeskEdition.bundled().snapshot()
        XCTAssertEqual(vectors.count, 4)
        for vector in vectors {
            let route = try snapshot.itinerary(vector.ids)
            XCTAssertEqual(route.siteIds, vector.expected)
            XCTAssertEqual(route.km, vector.km, accuracy: 0.001)
            XCTAssertEqual(route.stops.first?.kmFromPrevious, 0)
        }
    }

    func testInvalidRouteAndBoundaryCases() throws {
        let edition = try DeskEdition.bundled().snapshot()
        for ids in [[], ["central"], ["central", "central"], ["central", "private"]] {
            XCTAssertThrowsError(try edition.itinerary(ids))
        }
        XCTAssertEqual(try edition.itinerary(edition.catalog.map(\.id)).stops.count, 9)
        XCTAssertNil(edition.compare("central", "central"))
        XCTAssertNil(edition.compare("central", "private"))
        XCTAssertEqual(edition.compare("central", "michigan")?.yearGap, 17)
        XCTAssertEqual(edition.compare("central", "michigan")?.km, 2.1)
    }

    func testUTCBriefingAndLocalSearch() async throws {
        let store = LotDeskStore(defaults: try isolatedStore(), client: LotDeskClient(origin: ""))
        await store.refresh()
        let snapshot = try XCTUnwrap(store.snapshot)
        XCTAssertEqual(snapshot.digest(at: Date(timeIntervalSince1970: 0)).briefing.site.id, "randall")
        store.search("Detroit", kind: "Factory")
        XCTAssertEqual(store.searchHits.map(\.id), ["packard"])
        store.search("  ")
        XCTAssertFalse(store.searched)
        XCTAssertTrue(store.searchHits.isEmpty)
    }

    func testPrivateProgressSurvivesReopeningWithoutNetworkAndCanBeErased() async throws {
        let defaults = try isolatedStore()
        let offline = LotDeskClient(origin: "")
        let store = LotDeskStore(defaults: defaults, client: offline)
        await store.refresh()
        let item = try XCTUnwrap(store.checklist.first)
        store.toggleCheck(item)
        await store.toggleWatch(siteId: "central", reason: "Test")
        await store.sendReport(siteId: "central", status: "Repurposed", note: "Observation")
        await store.preview(note: "  Words stay\nhere.  ")
        XCTAssertEqual(store.notePreview?.words, 3)
        let reopened = LotDeskStore(defaults: defaults, client: offline)
        await reopened.refresh()
        XCTAssertTrue(reopened.watching("central"))
        XCTAssertEqual(reopened.checklist.first?.done, true)
        XCTAssertEqual(reopened.reports.count, 1)
        XCTAssertNil(reopened.notePreview)
        reopened.reset()
        let afterReset = LotDeskStore(defaults: defaults, client: offline)
        XCTAssertFalse(afterReset.watching("central"))
        XCTAssertTrue(afterReset.reports.isEmpty)
    }

    func testCorruptProgressIsPreserved() async throws {
        let defaults = try isolatedStore()
        let key = "lot.desk.progress.v1"
        let bytes = Data("invalid".utf8)
        defaults.set(bytes, forKey: key)
        let store = LotDeskStore(defaults: defaults, client: LotDeskClient(origin: ""))
        await store.refresh()
        XCTAssertNotNil(store.localWarning)
        await store.toggleWatch(siteId: "central", reason: "Test")
        XCTAssertEqual(defaults.data(forKey: key), bytes)
    }

    func testRejectCorruptionAndUnknownSchema() throws {
        let edition = try DeskEdition.bundled()
        XCTAssertThrowsError(try DeskEdition(bytes: Data(), expected: edition.checksum))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: edition.bytes) as? [String: Any])
        object["schema"] = 99
        let changed = try DeskEdition(bytes: JSONSerialization.data(withJSONObject: object))
        XCTAssertThrowsError(try changed.snapshot())
        object["schema"] = 1
        var catalog = try XCTUnwrap(object["catalog"] as? [[String: Any]])
        catalog[0]["opened"] = Int.min
        object["catalog"] = catalog
        let outOfRange = try DeskEdition(bytes: JSONSerialization.data(withJSONObject: object))
        XCTAssertThrowsError(try outOfRange.snapshot())
    }

    func testCachedUpdateOnlyAppliesToNextSession() async throws {
        let defaults = try isolatedStore()
        let original = try DeskEdition.bundled()
        let current = try original.snapshot()
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: original.bytes) as? [String: Any])
        object["revision"] = current.revision + 1
        let changed = try DeskEdition(bytes: JSONSerialization.data(withJSONObject: object))
        let status = try JSONSerialization.data(withJSONObject: [
            "schema": 1, "revision": current.revision + 1, "checksum": changed.checksum,
            "status": "ok", "edition": current.edition, "generatedAt": current.generatedAt
        ])
        let source = client { request in
            XCTAssertEqual(request.httpMethod, "GET")
            if request.url?.lastPathComponent == "status" { return (200, status) }
            XCTAssertEqual(request.url?.lastPathComponent, "snapshot")
            if request.value(forHTTPHeaderField: "If-None-Match") == "\"\(changed.checksum)\"" {
                return (304, Data())
            }
            return (200, changed.bytes)
        }
        let store = LotDeskStore(defaults: defaults, client: source)
        await store.refresh()
        XCTAssertTrue(store.hasUpdate)
        await store.refresh()
        XCTAssertTrue(store.reachable)
        XCTAssertEqual(store.snapshot?.revision, current.revision)
        let next = LotDeskStore(defaults: defaults, client: LotDeskClient(origin: ""))
        await next.refresh()
        XCTAssertEqual(next.snapshot?.revision, current.revision + 1)
        XCTAssertFalse(next.hasUpdate)
    }

    func testTransientFailureKeepsOfflineItinerary() async throws {
        let source = client { _ in throw URLError(.timedOut) }
        let store = LotDeskStore(defaults: try isolatedStore(), client: source)
        await store.refresh()
        XCTAssertFalse(store.reachable)
        XCTAssertNotNil(store.fault)
        await store.planTrip(siteIds: ["central", "michigan", "packard"])
        XCTAssertEqual(store.trip?.km, 7.5)
        await store.planTrip(siteIds: ["private", "michigan"])
        XCTAssertNil(store.trip)
    }

    func testRecoveryRevalidatesWithoutReplacingLocalProgress() async throws {
        let edition = try DeskEdition.bundled()
        let snapshot = try edition.snapshot()
        let metadata = try JSONSerialization.data(withJSONObject: [
            "schema": 1, "revision": snapshot.revision, "checksum": edition.checksum,
            "status": "ok", "edition": snapshot.edition, "generatedAt": snapshot.generatedAt
        ])
        let offline = client { _ in throw URLError(.notConnectedToInternet) }
        let store = LotDeskStore(defaults: try isolatedStore(), client: offline)
        await store.refresh()
        XCTAssertFalse(store.reachable)
        let first = try XCTUnwrap(store.checklist.first)
        store.toggleCheck(first)
        let host = try XCTUnwrap(URL(string: offline.origin)?.host)
        DeskStub.register(host) { request in
            if request.url?.lastPathComponent == "status" { return (200, metadata) }
            XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "\"\(edition.checksum)\"")
            return (304, Data())
        }
        await store.refresh()
        XCTAssertTrue(store.reachable)
        XCTAssertNil(store.fault)
        XCTAssertEqual(store.checklist.first?.done, true)
    }

    func testCancelPreventsRequests() async {
        let source = client { _ in
            XCTFail("Cancelled operations should not start a request")
            throw URLError(.cancelled)
        }
        let task = Task { @MainActor in try await source.status() }
        task.cancel()
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }
}
