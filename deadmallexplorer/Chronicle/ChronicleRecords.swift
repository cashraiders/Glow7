import Foundation

nonisolated struct ChronicleCitation: Codable, Hashable {
    let year: Int
    let title: String
    let detail: String
    let links: [String]

    init(_ event: LotEvent, at site: LotSite) {
        year = event.year
        title = event.title
        detail = event.detail
        links = site.sources
    }

    func matches(_ item: ChronicleEntry) -> Bool {
        year == item.year && title == item.title && detail == item.note
    }
}

nonisolated extension LotSite {
    func chronicleImage(for year: Int) -> LotPhoto? {
        if drawing?.year == year { return drawing }
        return photos.first { $0.year == year }
    }
}

nonisolated extension LotPhoto {
    func linkedTo(_ site: LotSite?) -> Bool {
        if !file.hasPrefix("user-") { return true }
        return site?.photos.contains(where: { $0.file == file }) == true
    }

    func chronicleCredit() -> String {
        [author, license].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func chronicleDescription() -> String {
        ["Image (\(year))", caption, chronicleCredit()].filter { !$0.isEmpty }.joined(separator: " — ")
    }
}

nonisolated struct ChronicleEntry: Codable, Identifiable, Hashable {
    var id = UUID()
    var year: Int
    var title: String
    var note: String
    var proposal = false
    var siteID: String?
    var siteName: String?
    var citation: ChronicleCitation?
    var photo: LotPhoto?

    static func imported(_ event: LotEvent, from site: LotSite) -> Self {
        Self(
            year: event.year, title: event.title, note: event.detail,
            siteID: site.id, siteName: site.name,
            citation: ChronicleCitation(event, at: site),
            photo: site.chronicleImage(for: event.year)
        )
    }

    func matches(_ event: LotEvent, at site: LotSite) -> Bool {
        siteID == site.id && citation?.year == event.year && citation?.title == event.title
    }

    func label() -> String {
        if let citation { return citation.matches(self) ? "Site record" : "Edited record" }
        return proposal ? "Proposal" : "My note"
    }

    func hasEdits() -> Bool {
        guard let citation else { return false }
        return !citation.matches(self)
    }

    @MainActor
    func linkedSite(in archive: LotArchive) -> LotSite? {
        siteID.flatMap(archive.site)
    }

    @MainActor
    func availablePhoto(in archive: LotArchive) -> LotPhoto? {
        guard let photo, photo.linkedTo(linkedSite(in: archive)) else { return nil }
        return photo
    }

    func summaryTitle() -> String { "\(year) · \(title)" }

    func references() -> [String] {
        var links = citation?.links ?? []
        for link in [photo?.source, photo?.licenseURL].compactMap({ $0 }) where !link.isEmpty && !links.contains(link) {
            links.append(link)
        }
        return links
    }
}

nonisolated struct ChronicleVolume: Codable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var description: String
    var updated = Date()
    var pinned = false
    var entries: [ChronicleEntry] = []

    func span() -> String {
        guard let first = entries.first, let last = entries.last else { return "No dates yet" }
        return first.year == last.year ? String(first.year) : "\(first.year)–\(last.year)"
    }

    func countLabel() -> String {
        ChronicleWords.events(entries.count)
    }

    func duration() -> String? {
        guard let first = entries.first, let last = entries.last else { return nil }
        let years = last.year - first.year
        guard years > 0 else { return nil }
        return years == 1 ? "1 year" : "\(years) years"
    }

    func sites() -> [String] {
        var seen = Set<String>()
        return entries.compactMap(\.siteName).filter { seen.insert($0).inserted }
    }

    func summary() -> String {
        if !description.isEmpty { return description }
        return sites().joined(separator: " · ")
    }

    @MainActor
    func cover(in archive: LotArchive) -> String? {
        let attached = entries.lazy.compactMap { $0.availablePhoto(in: archive) }
        if let linked = attached.first { return linked.file }
        return entries.lazy.compactMap { $0.linkedSite(in: archive)?.cover()?.file }.first
    }

    func missing(_ events: [LotEvent], at site: LotSite) -> [LotEvent] {
        events.filter { event in !entries.contains { $0.matches(event, at: site) } }
    }

    func ordered(_ latestFirst: Bool) -> [ChronicleEntry] {
        latestFirst ? entries.sorted { $0.year > $1.year } : entries
    }

    mutating func record(_ item: ChronicleEntry) {
        if let index = entries.firstIndex(where: { $0.id == item.id }) {
            entries[index] = item
        } else {
            entries.append(item)
        }
        arrange()
    }

    mutating func arrange() {
        entries.sort { $0.year < $1.year }
    }

    func duplicate() -> Self {
        var copy = self
        copy.id = UUID()
        copy.title = String("Copy of \(title)".prefix(ChronicleWords.nameLimit))
        copy.pinned = false
        return copy
    }

    func shareText() -> String {
        var bibliography: [String] = []
        var sections = [title, [span(), countLabel()].joined(separator: " · "), description]
        for entry in entries {
            sections.append(render(entry, references: &bibliography))
        }
        if !bibliography.isEmpty {
            let links = bibliography.enumerated().map { "[\($0.offset + 1)] \($0.element)" }
            sections.append("Sources\n" + links.joined(separator: "\n"))
        }
        sections.append("Created with Afterlot")
        return sections.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    private func render(_ entry: ChronicleEntry, references: inout [String]) -> String {
        var lines = ["\(entry.year) — \(entry.title)", [entry.siteName, entry.label()].compactMap { $0 }.joined(separator: " · "), entry.note]
        if let original = entry.citation, entry.hasEdits() {
            lines.append("Based on \(original.year) — \(original.title)")
        }
        if let photo = entry.photo { lines.append(photo.chronicleDescription()) }
        let numbers = entry.references().compactMap { link -> String? in
            if !references.contains(link) { references.append(link) }
            return references.firstIndex(of: link).map { "[\($0 + 1)]" }
        }
        if !numbers.isEmpty { lines.append(numbers.joined(separator: " ")) }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

nonisolated struct ChronicleQuery {
    private let term: String
    private var results: [String: Bool] = [:]

    init(_ term: String) { self.term = term }

    mutating func includes(_ book: ChronicleVolume) -> Bool {
        matches(book.title) || matches(book.description) || book.entries.contains { includes($0) }
    }

    mutating func includes(_ event: ChronicleEntry) -> Bool {
        matches(event.title) || matches(event.note) || matches(String(event.year))
            || matches(event.siteName) || matches(event.photo?.caption)
    }

    private mutating func matches(_ text: String?) -> Bool {
        guard let text, !text.isEmpty else { return false }
        if let result = results[text] { return result }
        let result = text.localizedStandardContains(term)
        if results.count < 2048 { results[text] = result }
        return result
    }
}

nonisolated enum ChronicleWords {
    static let nameLimit = 120
    static let summaryLimit = 600
    static let noteLimit = 3000

    static func events(_ count: Int) -> String {
        count == 1 ? "1 event" : "\(count) events"
    }

    static func volumes(_ count: Int) -> String {
        count == 1 ? "1 timeline" : "\(count) timelines"
    }

    static func clean(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func valid(_ text: String, limit: Int) -> Bool {
        !clean(text).isEmpty && text.count <= limit
    }

    static func year(_ text: String) -> Int? {
        let cleaned = clean(text)
        guard cleaned.count == 4, let year = Int(cleaned), (1000...9999).contains(year) else { return nil }
        return year
    }
}
