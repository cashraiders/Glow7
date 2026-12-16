import Foundation
import Observation

enum ChronicleOrder: String, CaseIterable {
    case recent = "Last edited"
    case title = "Title"
    case earliest = "First event"
    case most = "Most events"

    func precedes(_ a: ChronicleVolume, _ b: ChronicleVolume) -> Bool {
        if a.pinned != b.pinned { return a.pinned }
        switch self {
        case .title:
            let difference = a.title.localizedStandardCompare(b.title)
            if difference != .orderedSame { return difference == .orderedAscending }
        case .earliest:
            let left = a.entries.first?.year ?? Int.max
            let right = b.entries.first?.year ?? Int.max
            if left != right { return left < right }
        case .most:
            if a.entries.count != b.entries.count { return a.entries.count > b.entries.count }
        case .recent: break
        }
        return a.updated > b.updated
    }
}

@Observable
final class ChronicleLedger {
    private static let key = "afterlot.chronicle.volumes.1"
    private let defaults: UserDefaults
    private(set) var revision = 0
    private var volumes: [UUID: ChronicleVolume] = [:] {
        didSet { revision &+= 1 }
    }
    @ObservationIgnored private var saved: [String: Data]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saved = defaults.dictionary(forKey: Self.key) as? [String: Data] ?? [:]
        let decoder = PropertyListDecoder()
        for (key, data) in saved {
            if let volume = try? decoder.decode(ChronicleVolume.self, from: data), volume.id.uuidString == key {
                volumes[volume.id] = volume
            }
        }
    }

    var count: Int { volumes.count }

    func reset() {
        volumes.removeAll()
        saved.removeAll()
        defaults.removeObject(forKey: Self.key)
    }

    func volume(_ id: UUID) -> ChronicleVolume? {
        volumes[id]
    }

    func find(matching ids: Set<UUID>? = nil, order: ChronicleOrder = .recent) -> [ChronicleVolume] {
        guard let ids else { return volumes.values.sorted(by: order.precedes) }
        return volumes.values.filter { ids.contains($0.id) }.sorted(by: order.precedes)
    }

    func matchingIDs(_ term: String) async -> Set<UUID> {
        await Self.search(term, in: volumes)
    }

    @concurrent nonisolated private static func search(_ term: String, in books: [UUID: ChronicleVolume]) async -> Set<UUID> {
        var query = ChronicleQuery(term)
        var matches: Set<UUID> = []
        for (id, book) in books {
            if Task.isCancelled { break }
            if query.includes(book) { matches.insert(id) }
        }
        return matches
    }

    func totalEntries() -> Int {
        volumes.values.reduce(0) { $0 + $1.entries.count }
    }

    func delete(_ id: UUID) {
        volumes[id] = nil
        saved[id.uuidString] = nil
        defaults.set(saved, forKey: Self.key)
    }

    func togglePin(_ volume: ChronicleVolume) throws {
        var changed = volume
        changed.pinned.toggle()
        try persist(changed, keepDate: true)
    }

    func duplicate(_ volume: ChronicleVolume) throws -> UUID {
        let copy = volume.duplicate()
        try persist(copy)
        return copy.id
    }

    func remove(_ entry: ChronicleEntry, in volume: ChronicleVolume) throws {
        var changed = volume
        changed.entries.removeAll { $0.id == entry.id }
        try persist(changed)
    }

    func write(_ item: ChronicleEntry, in volume: ChronicleVolume) throws {
        var changed = volume
        changed.record(item)
        try persist(changed)
    }

    func revise(_ volume: ChronicleVolume, title: String, summary: String) throws {
        var changed = volume
        changed.title = ChronicleWords.clean(title)
        changed.description = ChronicleWords.clean(summary)
        try persist(changed)
    }

    func create(_ title: String, summary: String, events: [ChronicleEntry]) throws -> UUID {
        var new = ChronicleVolume(
            title: ChronicleWords.clean(title),
            description: ChronicleWords.clean(summary), entries: events
        )
        new.arrange()
        try persist(new)
        return new.id
    }

    func add(_ events: [LotEvent], at site: LotSite, to volume: ChronicleVolume) throws {
        var changed = volume
        let fresh = volume.missing(events, at: site)
        guard !fresh.isEmpty else { return }
        changed.entries += fresh.map { .imported($0, from: site) }
        changed.arrange()
        try persist(changed)
    }

    private func persist(_ volume: ChronicleVolume, keepDate: Bool = false) throws {
        var record = volume
        if !keepDate { record.updated = Date() }
        let data = try PropertyListEncoder().encode(record)
        saved[record.id.uuidString] = data
        defaults.set(saved, forKey: Self.key)
        volumes[record.id] = record
    }
}

@Observable
final class ChronicleDesk {
    enum Sheet: Identifiable {
        case start(LotSite?)
        case rename(ChronicleVolume)
        case write(ChronicleVolume, ChronicleEntry?)
        case add(ChronicleVolume)

        var id: String {
            switch self {
            case .start(let site): "start-\(site?.id ?? "")"
            case .rename(let book): "rename-\(book.id)"
            case .write(_, let event): "write-\(event?.id.uuidString ?? "")"
            case .add(let book): "add-\(book.id)"
            }
        }
    }

    var sheet: Sheet?
    var deleteVolume: ChronicleVolume?
    var deleteEntry: ChronicleEntry?
    var failure = false
    private var pendingVolume: UUID?

    func finishCreation(_ id: UUID) {
        pendingVolume = id
        sheet = nil
    }

    func takeCreated() -> UUID? {
        defer { pendingVolume = nil }
        return pendingVolume
    }

    func commit(_ operation: () throws -> Void) {
        do { try operation() }
        catch { failure = true }
    }
}

struct ChronicleEntryDraft: Equatable {
    var year = ""
    var headline = ""
    var note = ""
    var proposal = false
    var siteID: String?
    var photograph: LotPhoto?

    init(_ existing: ChronicleEntry?, site: String?) {
        siteID = site
        guard let existing else { return }
        year = String(existing.year)
        headline = existing.title
        note = existing.note
        proposal = existing.proposal
        siteID = existing.siteID
        photograph = existing.photo
    }

    func valid() -> Bool {
        ChronicleWords.year(year) != nil
            && ChronicleWords.valid(headline, limit: ChronicleWords.nameLimit)
            && note.count <= ChronicleWords.noteLimit
    }

    func resolve(_ existing: ChronicleEntry?, in archive: LotArchive) -> ChronicleEntry? {
        guard valid(), let number = ChronicleWords.year(year) else { return nil }
        var result = existing ?? ChronicleEntry(year: number, title: "", note: "")
        result.year = number
        result.title = ChronicleWords.clean(headline)
        result.note = ChronicleWords.clean(note)
        result.proposal = proposal
        result.siteID = siteID
        result.siteName = siteID.flatMap { archive.site($0)?.name }
        if let existing, existing.siteID == siteID, result.siteName == nil {
            result.siteName = existing.siteName
        }
        result.photo = photograph
        return result
    }

    mutating func chooseSite(_ id: String?) {
        if siteID != id {
            siteID = id
            photograph = nil
        }
    }

    mutating func toggle(_ photo: LotPhoto) {
        photograph = photo.file == photograph?.file ? nil : photo
        if year.isEmpty, photograph != nil { year = String(photo.year) }
    }

    mutating func restore(_ source: ChronicleCitation) {
        year = String(source.year)
        headline = source.title
        note = source.detail
    }

    func changed(from source: ChronicleCitation) -> Bool {
        year != String(source.year) || headline != source.title || note != source.detail
    }
}
