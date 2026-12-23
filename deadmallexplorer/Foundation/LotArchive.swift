import SwiftUI

enum LotDefaults {
    nonisolated static var testing: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTesting") || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #else
        false
        #endif
    }

    static let store: UserDefaults = {
        guard testing else { return .standard }
        let name = "Afterlot.IsolatedTests"
        let defaults = UserDefaults(suiteName: name)!
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-resetTesting") {
            defaults.removePersistentDomain(forName: name)
            LotMedia.purgeOrphans(keeping: [])
            try? TimelinePackage.eraseBackup()
        }
        if args.contains("-skipTour") { defaults.set(true, forKey: "lot.introduced") }
        return defaults
    }()


    static let vault: ResearchVault = {
        _ = store
        let folder = LotMedia.folder().appendingPathComponent("Research")
        let vault = ResearchVault(folder: folder) { ResearchNotice.shared.message = $0 }
        if testing && ProcessInfo.processInfo.arguments.contains("-resetTesting") {
            for key in ["lot.personal.v1", "lot.shelf.v1", "lot.recent.v1", "afterlot.chronicle.volumes.1"] { vault.erase(key) }
        }
        return vault
    }()

    static func read<Model: Codable>(_ type: Model.Type, _ key: String,
                                     vault: ResearchVault = LotDefaults.vault, store: UserDefaults = LotDefaults.store) -> Model? {
        vault.read(type, key: key) {
            guard let data = store.data(forKey: key) else { return nil }
            return try JSONDecoder().decode(type, from: data)
        }
    }

    @discardableResult
    static func write<Model: Codable>(_ value: Model, _ key: String,
                                      vault: ResearchVault = LotDefaults.vault, store: UserDefaults = LotDefaults.store) -> Bool {
        do {
            try vault.save(value, key: key)
            store.removeObject(forKey: key)
            return true
        } catch {
            vault.report("Changes could not be written. Check your storage before leaving the app.")
            return false
        }
    }

    @discardableResult
    static func remove(_ key: String, vault: ResearchVault = LotDefaults.vault,
                       store: UserDefaults = LotDefaults.store) -> Bool {
        guard vault.erase(key) else { return false }
        store.removeObject(forKey: key)
        return true
    }
}

nonisolated private enum BundledArchive {
    static func read() throws -> [LotSite] {
        let sites = try records("Archive", as: LotSite.self)
        let surveys = try records("Orbit", as: LotOrbit.self)
        let bySite = try indexSurveys(surveys)
        return sites.map { attachSurvey(bySite[$0.id], to: $0) }
    }

    private static func indexSurveys(_ surveys: [LotOrbit]) throws -> [String: LotOrbit] {
        var index: [String: LotOrbit] = [:]
        for survey in surveys {
            guard index.updateValue(survey, forKey: survey.id) == nil else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        return index
    }

    private static func attachSurvey(_ survey: LotOrbit?, to site: LotSite) -> LotSite {
        var item = site
        item.aerial = survey?.aerial
        item.satellite = survey?.photos
        return item
    }

    private static func records<T: Decodable>(_ name: String, as type: T.Type) throws -> [T] {
        let items = try JSONDecoder().decode([T].self, from: contents(of: name))
        guard !items.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return items
    }

    private static func contents(of name: String) throws -> Data {
        guard let file = Bundle.main.url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try Data(contentsOf: file)
    }
}

@Observable final class LotArchive {
    private(set) var sites: [LotSite] = []
    private var siteIndices: [String: Int] = [:]
    private(set) var failed = false
    private var bundled: [LotSite] = []
    private var ownSites: [LotSite] = []
    private static let personalKey = "lot.personal.v1"

    func load() async {
        failed = false
        do {
            bundled = try await Task.detached(priority: .userInitiated) { try BundledArchive.read() }.value
            ownSites = LotDefaults.read([LotSite].self, Self.personalKey) ?? []
            assemble()
            removeObsoletePreferences()
        } catch { failed = true }
    }

    private func removeObsoletePreferences() {
        for key in ["lot.catalog.v1", "lot.site", "lot.lastCheck"] where LotDefaults.store.object(forKey: key) != nil {
            LotDefaults.remove(key)
        }
    }

    func site(_ id: String) -> LotSite? {
        guard let index = siteIndices[id] else { return nil }
        return sites[index]
    }
    func personal() -> [LotSite] { ownSites }
    func photoCount() -> Int { sites.reduce(0) { $0 + $1.withDrawings().count } }
    func records(_ ids: [String]) -> [LotSite] { ids.compactMap(site) }

    private func assemble() {
        let records = bundled + ownSites
        sites = records
        siteIndices = Dictionary(records.indices.lazy.map { (records[$0].id, $0) },
                                 uniquingKeysWith: { first, _ in first })
    }

    @discardableResult
    func store(_ record: LotSite) -> Bool {
        guard record.owned() else { return false }
        let previous = ownSites
        let before = personalFiles()
        upsert(record)
        guard LotDefaults.write(ownSites, Self.personalKey) else { ownSites = previous; return false }
        assemble()
        discardRemovedPhotos(before)
        return true
    }

    private func upsert(_ record: LotSite) {
        if let index = ownSites.firstIndex(where: { $0.id == record.id }) {
            ownSites[index] = record
        } else {
            ownSites.append(record)
        }
    }

    func delete(_ id: String) -> Bool {
        guard let record = site(id), record.owned() else { return false }
        let retained = ownSites.filter { $0.id != id }
        guard LotDefaults.write(retained, Self.personalKey) else { return false }
        ownSites = retained
        assemble()
        discardRemovedPhotos(Set(record.photos.map(\.file)))
        return true
    }

    private func personalFiles() -> Set<String> { Set(ownSites.flatMap { $0.photos.map(\.file) }) }

    private func discardRemovedPhotos(_ previous: Set<String>) {
        let removed = previous.subtracting(personalFiles())
        guard !removed.isEmpty, LotDefaults.vault.refreshBackup(Self.personalKey) else { return }
        Task.detached { LotMedia.discard(removed) }
    }

    func reset() {
        guard LotDefaults.remove(Self.personalKey) else { return }
        ownSites.removeAll()
        assemble()
        LotMedia.purgeOrphans(keeping: [])
        Task { await LotDecoder.shared.clear() }
    }
}
