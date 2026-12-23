import Foundation
import CryptoKit

nonisolated enum LotDeskFault: Error {
    case badOrigin, badResponse, incompatible, invalidPlan
}

/// Restrict traffic to the configured endpoint, including during HTTP redirects.
nonisolated private final class DeskRedirectPolicy: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

nonisolated struct DeskEdition: Codable, Sendable {
    let bytes: Data
    let checksum: String

    init(bytes: Data, expected: String? = nil) throws {
        self.bytes = bytes
        checksum = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        if let expected, checksum != expected { throw LotDeskFault.incompatible }
    }

    func snapshot(seed: DeskSnapshot? = nil) throws -> DeskSnapshot {
        guard bytes.count <= 512_000 else { throw LotDeskFault.incompatible }
        let result = try JSONDecoder().decode(DeskSnapshot.self, from: bytes)
        try result.validate(against: seed)
        return result
    }

    static func bundled() throws -> Self {
        guard let file = Bundle.main.url(forResource: "LotDeskSeed", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Self(bytes: Data(contentsOf: file))
    }
}

/// No transport methods accept notes, search text, user coordinates or private records.
nonisolated struct LotDeskClient: Sendable {
    var origin: String = LotDeskOrigin.current
    var session: URLSession = LotDeskClient.transport

    private static let transport: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 10
        return URLSession(configuration: config)
    }()

    func status() async throws -> DeskStatus {
        let (data, _) = try await request("status")
        let info = try JSONDecoder().decode(DeskStatus.self, from: data)
        guard info.status == "ok", info.schema == 1, info.checksum.count == 64 else {
            throw LotDeskFault.incompatible
        }
        return info
    }

    func update(info: DeskStatus, current: String, seed: DeskSnapshot) async throws -> DeskEdition? {
        let (data, code) = try await request("snapshot", etag: current)
        if code == 304 {
            guard current == info.checksum else { throw LotDeskFault.incompatible }
            return nil
        }
        let edition = try DeskEdition(bytes: data, expected: info.checksum)
        let parsed = try edition.snapshot(seed: seed)
        guard parsed.revision == info.revision else { throw LotDeskFault.incompatible }
        return edition
    }

    private struct Configuration: Encodable {
        let schema = 1
        let siteIds: [String]
    }

    private struct Validation: Decodable {
        let valid: Bool
        let count: Int
        let schema: Int
    }

    func verify(_ ids: [String], using snapshot: DeskSnapshot) async throws {
        let local = try snapshot.itinerary(ids)
        let data = try JSONEncoder().encode(Configuration(siteIds: ids))
        let (check, _) = try await request("validate", body: data)
        let result = try JSONDecoder().decode(Validation.self, from: check)
        guard result.valid, result.count == ids.count, result.schema == 1 else { throw LotDeskFault.invalidPlan }
        let (answer, _) = try await request("itinerary", body: data)
        let remote = try JSONDecoder().decode(DeskItinerary.self, from: answer)
        guard remote.siteIds == local.siteIds, remote.stops.map(\.siteId) == local.siteIds,
              abs(remote.km - local.km) < 0.001,
              zip(remote.stops, local.stops).allSatisfy({ abs($0.kmFromPrevious - $1.kmFromPrevious) < 0.001 })
        else { throw LotDeskFault.incompatible }
    }

    private func request(_ endpoint: String, body: Data? = nil, etag: String? = nil) async throws -> (Data, Int) {
        guard let base = URL(string: origin), base.host != nil, base.user == nil, base.password == nil,
              base.query == nil, base.fragment == nil else { throw LotDeskFault.badOrigin }
        #if DEBUG && targetEnvironment(simulator)
        guard base.scheme == "https" || (base.scheme == "http" && base.host == "127.0.0.1")
        else { throw LotDeskFault.badOrigin }
        #else
        guard base.scheme == "https" else { throw LotDeskFault.badOrigin }
        #endif
        var request = URLRequest(url: base.appending(path: "api/v1/\(endpoint)"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpMethod = "POST"
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let etag { request.setValue("\"\(etag)\"", forHTTPHeaderField: "If-None-Match") }
        var canRetry = body == nil
        while true {
            try Task.checkCancellation()
            do {
                let (data, reply) = try await session.data(for: request, delegate: DeskRedirectPolicy())
                try Task.checkCancellation()
                guard let http = reply as? HTTPURLResponse else { throw LotDeskFault.badResponse }
                if http.statusCode == 304 && etag != nil { return (Data(), 304) }
                if [502, 503, 504].contains(http.statusCode) { throw URLError(.cannotConnectToHost) }
                guard http.statusCode == 200, http.mimeType == "application/json", data.count <= 512_000 else {
                    throw LotDeskFault.badResponse
                }
                return (data, http.statusCode)
            } catch let error as URLError where canRetry &&
                        [.timedOut, .networkConnectionLost, .cannotConnectToHost].contains(error.code) {
                canRetry = false
                try await Task.sleep(for: .milliseconds(300))
            }
        }
    }
}
