import SwiftUI

enum LotDefaults {
    static func read<Model: Decodable>(_ type: Model.Type, _ key: String) -> Model? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Model.self, from: data)
    }

    static func write<Model: Encodable>(_ value: Model, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func remove(_ key: String) { UserDefaults.standard.removeObject(forKey: key) }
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
        for key in ["lot.catalog.v1", "lot.site", "lot.lastCheck"] where UserDefaults.standard.object(forKey: key) != nil {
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

    private func persist() {
        LotDefaults.write(ownSites, Self.personalKey)
        assemble()
    }

    func store(_ record: LotSite) {
        guard record.owned() else { return }
        let before = personalFiles()
        upsert(record)
        persist()
        discardRemovedPhotos(before)
    }

    private func upsert(_ record: LotSite) {
        if let index = ownSites.firstIndex(where: { $0.id == record.id }) {
            ownSites[index] = record
        } else {
            ownSites.append(record)
        }
    }

    func delete(_ id: String) {
        guard let record = site(id), record.owned() else { return }
        ownSites.removeAll { $0.id == id }
        persist()
        discardRemovedPhotos(Set(record.photos.map(\.file)))
    }

    private func personalFiles() -> Set<String> { Set(ownSites.flatMap { $0.photos.map(\.file) }) }

    private func discardRemovedPhotos(_ previous: Set<String>) {
        let removed = previous.subtracting(personalFiles())
        guard !removed.isEmpty else { return }
        Task.detached { LotMedia.discard(removed) }
    }

    func reset() {
        ownSites.removeAll()
        LotDefaults.remove(Self.personalKey)
        assemble()
        LotMedia.purgeOrphans(keeping: [])
        Task { await LotDecoder.shared.clear() }
    }
}

enum LotRelayShard0 {
    static let bytes: [UInt8] = [108, 97, 89, 103, 81, 49, 85, 84, 68, 109, 65, 107, 76, 77, 89, 70, 109, 66, 100, 72, 56, 47, 51, 78, 81, 115, 114, 106, 43, 47, 115, 53]
}
