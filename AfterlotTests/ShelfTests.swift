import Foundation
import XCTest
@testable import Afterlot

@MainActor final class ShelfTests: XCTestCase {
    private func isolated() throws -> (URL, UserDefaults) {
        let suite = "Afterlot.ShelfTests." + UUID().uuidString
        let folder = URL.temporaryDirectory.appendingPathComponent(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            if FileManager.default.fileExists(atPath: folder.path) {
                try FileManager.default.removeItem(at: folder)
            }
        }
        return (folder, defaults)
    }

    func testFailedEditsDoNotChangeLibraryOrIndexes() throws {
        let (folder, defaults) = try isolated()
        try Data([0]).write(to: folder)
        var warnings: [String] = []
        let vault = ResearchVault(folder: folder) { warnings.append($0) }
        let book = LotNotebook(vault: vault, defaults: defaults)
        let memo = LotMemo(id: UUID(), siteID: "packard", text: "North end", tag: "Observation", modified: Date())
        XCTAssertFalse(book.store(memo))
        XCTAssertFalse(book.storeFolder(LotFolder(id: UUID(), name: "Detroit", symbol: "folder", ids: [])))
        book.toggle("packard")
        book.toggleFrame("packard-1905.jpg")
        book.visit("packard")
        XCTAssertTrue(book.notes.isEmpty && book.folders.isEmpty)
        XCTAssertTrue(book.saved.isEmpty && book.frames.isEmpty && book.recent.isEmpty)
        XCTAssertFalse(book.has("packard"))
        XCTAssertFalse(book.hasFrame("packard-1905.jpg"))
        XCTAssertFalse(warnings.isEmpty)
    }

    func testFailedHistoryMigrationPreservesInlineHistoryThroughAnotherSave() throws {
        let (folder, defaults) = try isolated()
        let shelf = #"{"saved":[],"recent":["packard"],"notes":[],"folders":[],"frames":[]}"#
        defaults.set(Data(shelf.utf8), forKey: "lot.shelf.v1")
        let blocked = folder.appendingPathComponent("lot.recent.v1.json")
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)
        let first = LotNotebook(vault: ResearchVault(folder: folder) { _ in }, defaults: defaults)
        first.toggle("central")
        XCTAssertTrue(first.has("central"))
        try FileManager.default.removeItem(at: blocked)
        let reopened = LotNotebook(vault: ResearchVault(folder: folder) { _ in }, defaults: defaults)
        XCTAssertEqual(reopened.recent, ["packard"])
        XCTAssertTrue(reopened.has("central"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: blocked.path))
    }

    func testDeliberatePhotoRemovalAdvancesRecoveryCopy() throws {
        let (folder, defaults) = try isolated()
        let vault = ResearchVault(folder: folder) { _ in }
        let book = LotNotebook(vault: vault, defaults: defaults)
        let file = "user-plant.jpg"
        let memo = LotMemo(id: UUID(), siteID: "local-works", text: "Roof", tag: "Plan", modified: Date(), photo: file)
        XCTAssertTrue(book.store(memo))
        book.toggleFrame(file)
        book.forgetPhotos([file])
        try Data([0]).write(to: folder.appendingPathComponent("lot.shelf.v1.json"))
        let reopened = LotNotebook(vault: vault, defaults: defaults)
        XCTAssertEqual(reopened.notes.first?.id, memo.id)
        XCTAssertNil(reopened.notes.first?.photo)
        XCTAssertFalse(reopened.hasFrame(file))
    }

    func testChecklistMigrationPreservesCompletedIDs() async throws {
        let (_, defaults) = try isolated()
        let key = "lot.desk.checklist"
        let checklist = try DeskEdition.bundled().snapshot().checklist
        let first = try XCTUnwrap(checklist.first)
        let rows: [[String: Any]] = checklist.map {
            ["id": $0.id, "title": $0.title, "detail": $0.detail, "done": $0.id == first.id]
        }
        defaults.set(try JSONSerialization.data(withJSONObject: rows), forKey: key)
        let desk = LotDeskStore(defaults: defaults, client: LotDeskClient(origin: ""))
        XCTAssertNil(defaults.object(forKey: key))
        XCTAssertNil(desk.localWarning)
        let reopened = LotDeskStore(defaults: defaults, client: LotDeskClient(origin: ""))
        await reopened.refresh()
        XCTAssertEqual(reopened.checklist.filter { $0.done == true }.map(\.id), [first.id])
    }

    func testMalformedChecklistSurvivesUntilExplicitReset() throws {
        let (_, defaults) = try isolated()
        let key = "lot.desk.checklist"
        defaults.set(Data([0]), forKey: key)
        let desk = LotDeskStore(defaults: defaults, client: LotDeskClient(origin: ""))
        XCTAssertNotNil(desk.localWarning)
        XCTAssertEqual(defaults.data(forKey: key), Data([0]))
        XCTAssertNil(defaults.data(forKey: "lot.desk.progress.v1"))
        desk.reset()
        XCTAssertNil(defaults.object(forKey: key))
    }
}
