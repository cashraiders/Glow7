import XCTest
import SwiftUI
import RealityKit
@testable import Afterlot

@MainActor final class ResearchTests: XCTestCase {
    private let key = "afterlot.chronicle.volumes.1"

    private func isolated() throws -> (URL, UserDefaults, ResearchVault) {
        let suite = "Afterlot.test." + UUID().uuidString
        let folder = URL.temporaryDirectory.appendingPathComponent(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        }
        let vault = ResearchVault(folder: folder) { _ in }
        return (folder, defaults, vault)
    }

    private func plant() async throws -> LotSite {
        let archive = LotArchive()
        await archive.load()
        return try XCTUnwrap(archive.site("packard"))
    }

    func testEveryBundledPhotoHasAttributionAndDecodes() async throws {
        let archive = LotArchive()
        await archive.load()
        XCTAssertFalse(archive.failed)
        let sites = archive.sites.filter { !$0.owned() }
        XCTAssertEqual(Set(sites.map(\.id)).count, 9)
        let frames = sites.flatMap { $0.withDrawings() }
        XCTAssertEqual(Set(frames.map(\.file)).count, 71)
        for frame in frames {
            let url = try XCTUnwrap(LotMedia.url(frame.file), frame.file)
            let source = try XCTUnwrap(LotMedia.source(url), frame.file)
            XCTAssertNotNil(LotMedia.downsample(source, pixels: 24), frame.file)
            XCTAssertFalse(frame.author.isEmpty)
            XCTAssertFalse(frame.license.isEmpty)
            XCTAssertNotNil(frame.sourceLink(), frame.file)
        }
    }

    func testUSDZSelectionMatchesPublishedPlanAndIndependentClones() async throws {
        let first = try await PlantResource.shared.instance()
        let second = try await PlantResource.shared.instance()
        XCTAssertEqual(PlantPart.allCases.map { $0.zone.name }, PackardTrace.study().zones.map(\.name))
        for part in PlantPart.allCases {
            let node = try XCTUnwrap(first.findEntity(named: part.rawValue))
            XCTAssertGreaterThan(node.visualBounds(relativeTo: first).extents.x, 0)
            node.isEnabled = false
            XCTAssertEqual(second.findEntity(named: part.rawValue)?.isEnabled, true)
        }
        let bounds = second.visualBounds(relativeTo: nil)
        XCTAssertEqual(bounds.extents.x, 8.2, accuracy: 0.3)
        XCTAssertLessThan(bounds.extents.y, bounds.extents.z)
        PlantResource.shared.release()
    }

    func testCameraSurvivesSceneRecreationAndResetsExplicitly() {
        let camera = PlantCameraState()
        camera.frame(.bridge, reset: 0, overview: false)
        XCTAssertEqual(camera.lens.zoom, 2.45)
        camera.lens.orbit(dx: 45, dy: -16)
        camera.lens.magnify(0.7)
        let edited = camera.lens
        camera.frame(.bridge, reset: 0, overview: false)
        XCTAssertEqual(camera.lens, edited)
        camera.frame(.south, reset: 0, overview: false)
        XCTAssertEqual(camera.lens.yaw, edited.yaw)
        XCTAssertEqual(camera.lens.zoom, 1.68)
        camera.frame(nil, reset: 1, overview: false)
        XCTAssertEqual(camera.lens, PlantLens())
    }

    func testSceneTeardownReleasesDriversAndViews() async {
        let camera = PlantCameraState()
        for _ in 0..<3 {
            weak var previous: PlantScene.Driver?
            weak var renderView: UIView?
            autoreleasepool {
                let surface = PlantScene(part: .constant(.bridge), phase: .constant(.preparing),
                                         bridgePresent: true, reset: 0, reduced: true,
                                         overview: false, cameraState: camera)
                let driver = surface.makeCoordinator()
                let holder = UIView()
                driver.attach(to: holder)
                previous = driver
                renderView = holder.subviews.first
                driver.stop()
                XCTAssertTrue(holder.subviews.isEmpty)
            }
            await Task.yield()
            XCTAssertNil(previous)
            XCTAssertNil(renderView)
        }
    }

    func testLensClampAndRotation() {
        var lens = PlantLens()
        let original = lens.position(around: .zero)
        lens.orbit(dx: 120, dy: 900)
        XCTAssertNotEqual(lens.position(around: .zero), original)
        XCTAssertEqual(lens.pitch, 1.43)
        lens.orbit(dx: -120, dy: -900)
        XCTAssertEqual(lens.pitch, 0.08)
        lens.magnify(40)
        XCTAssertEqual(lens.zoom, 3.2)
        lens.magnify(0)
        XCTAssertEqual(lens.zoom, 0.77)
    }

    func testStudyWritesThreeCitedDatesAcrossSixtySixYears() async throws {
        let (_, defaults, vault) = try isolated()
        let site = try await plant()
        let sequence = PlantSequence(site: site)
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        let id = try sequence.save(to: ledger)
        let restored = ChronicleLedger(defaults: defaults, vault: vault)
        let book = try XCTUnwrap(restored.volume(id))
        XCTAssertEqual(book.entries.map(\.year), [1958, 2019, 2024])
        XCTAssertEqual(book.duration(), "66 years")
        XCTAssertTrue(book.entries.allSatisfy { $0.citation?.matches($0) == true })
        XCTAssertEqual(book.entries[1].title, "The bridge comes down")
        let matches = await restored.matchingIDs("bridge")
        XCTAssertEqual(matches, [id])
        let missing = book.missing(site.events, at: site)
        XCTAssertEqual(missing.count, 3)
        try restored.add(site.events, at: site, to: book)
        XCTAssertEqual(restored.totalEntries(), 6)
    }

    func testSelectionLimitsAndUnknownDates() async throws {
        let (_, defaults, vault) = try isolated()
        var study = PlantSequence(site: try await plant())
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        study.toggle(2019)
        study.toggle(1958)
        XCTAssertThrowsError(try study.save(to: ledger))
        study.toggle(2085)
        XCTAssertThrowsError(try study.save(to: ledger))
        XCTAssertEqual(ledger.count, 0)
        study.toggle(2085)
        study.toggle(2019)
        _ = try study.save(to: ledger)
        XCTAssertEqual(ledger.totalEntries(), 2)
    }

    func testOriginalPropertyListMigrationAndReset() throws {
        let (folder, defaults, vault) = try isolated()
        let volume = ChronicleVolume(title: "Boulevard", description: "")
        defaults.set([volume.id.uuidString: try PropertyListEncoder().encode(volume)], forKey: key)
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        XCTAssertEqual(ledger.volume(volume.id)?.title, "Boulevard")
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(key + ".json").path))
        try ledger.togglePin(volume)
        XCTAssertNil(defaults.object(forKey: key))
        ledger.reset()
        XCTAssertEqual(ChronicleLedger(defaults: defaults, vault: vault).count, 0)
    }

    func testBrokenLegacyVolumeCannotBeOverwritten() throws {
        let (_, defaults, vault) = try isolated()
        defaults.set(["damaged": Data([1])], forKey: key)
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        XCTAssertThrowsError(try ledger.create("Attempt", summary: "", events: []))
        XCTAssertNotNil(defaults.dictionary(forKey: key))
        XCTAssertEqual(ledger.count, 0)
    }

    func testLastGoodGenerationAndFutureSchemaProtection() throws {
        let (folder, _, _) = try isolated()
        var warnings = [String]()
        let vault = ResearchVault(folder: folder) { warnings.append($0) }
        let url = folder.appendingPathComponent("shelf.json")
        try vault.save([1], key: "shelf")
        try vault.save([1, 2], key: "shelf")
        try Data("bad".utf8).write(to: url)
        XCTAssertEqual(vault.read([Int].self, key: "shelf") { nil }, [1])
        XCTAssertEqual(warnings.count, 1)
        let future = Data(#"{"version":2,"records":[4]}"#.utf8)
        try future.write(to: url)
        XCTAssertNil(vault.read([Int].self, key: "shelf") { nil })
        XCTAssertThrowsError(try vault.save([5], key: "shelf"))
        XCTAssertEqual(try Data(contentsOf: url), future)
    }

    func testFailedStorageDoesNotAdvanceHistory() throws {
        let (folder, defaults, vault) = try isolated()
        try Data([0]).write(to: folder)
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        XCTAssertThrowsError(try ledger.create("No directory", summary: "", events: []))
        XCTAssertEqual(ledger.count, 0)
    }

    func testUndoAndRedoAreBoundedAndBranchPerVolume() throws {
        let (_, defaults, vault) = try isolated()
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        let id = try ledger.create("Original", summary: "", events: [])
        for i in 1...18 {
            try ledger.revise(XCTUnwrap(ledger.volume(id)), title: String(i), summary: "")
        }
        for _ in 1...19 { try ledger.step(id, redo: false) }
        XCTAssertEqual(ledger.volume(id)?.title, "2")
        XCTAssertFalse(ledger.canUndo(id))
        try ledger.step(id, redo: true)
        XCTAssertEqual(ledger.volume(id)?.title, "3")
        try ledger.togglePin(XCTUnwrap(ledger.volume(id)))
        XCTAssertFalse(ledger.canRedo(id))
        ledger.delete(id)
        XCTAssertNil(ledger.volume(id))
        XCTAssertFalse(ledger.canUndo(id))
    }

    func testJSONRoundTripAndLocalEditsWin() async throws {
        let (folder, defaults, vault) = try isolated()
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        let id = try PlantSequence(site: await plant()).save(to: ledger)
        let url = folder.appendingPathComponent("export.json")
        try TimelinePackage(timelines: ledger.find()).encoded().write(to: url)
        let decoded = try TimelinePackage.read(url)
        ledger.reset()
        XCTAssertEqual(try ledger.merge(decoded), 1)
        try ledger.revise(XCTUnwrap(ledger.volume(id)), title: "New title", summary: "")
        XCTAssertEqual(try ledger.merge(decoded), 0)
        XCTAssertEqual(ledger.volume(id)?.title, "New title")
        XCTAssertEqual(ledger.totalEntries(), 3)
    }

    func testRejectsInvalidImportAndDuplicateIdentifiers() throws {
        var item = ChronicleVolume(title: "Office", description: "")
        XCTAssertThrowsError(try TimelinePackage(timelines: [item, item]).validate())
        item.entries = [ChronicleEntry(year: 999, title: "Wrong date", note: "")]
        XCTAssertThrowsError(try TimelinePackage(timelines: [item]).validate())
        item.entries[0].year = 1000
        XCTAssertNoThrow(try TimelinePackage(timelines: [item]).validate())
        item.entries.append(item.entries[0])
        XCTAssertThrowsError(try TimelinePackage(timelines: [item]).validate())
        XCTAssertThrowsError(try TimelinePackage.parse(Data([0])))
        XCTAssertThrowsError(try TimelinePackage.parse(Data(#"{"schema":3,"timelines":[]}"#.utf8)))
    }

    func testCoordinatorPreservesTabAndDismissalState() async throws {
        let site = try await plant()
        let router = LotCoordinator()
        router.go(.plant(.bridge))
        router.go(.studyPlan(4))
        XCTAssertEqual(router.explore.count, 2)
        router.compare(site, .satellite)
        XCTAssertEqual(router.viewer?.layer, .satellite)
        XCTAssertEqual(router.viewer?.compare, true)
        router.viewer = nil
        router.openTimeline(UUID())
        XCTAssertEqual(router.timelines.count, 1)
        XCTAssertEqual(router.tab, .timelines)
        router.showLibrary(.bookmarks)
        router.openNotes(site)
        XCTAssertEqual(router.library.count, 1)
        router.clearHistory()
        XCTAssertTrue(router.library.isEmpty && router.explore.isEmpty && router.timelines.isEmpty)
    }
}
