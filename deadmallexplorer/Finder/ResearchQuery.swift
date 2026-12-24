import Foundation

nonisolated enum ResearchCategory: String, Codable, CaseIterable, Identifiable {
    case sites = "Sites", events = "Events", images = "Images", sources = "Sources"
    case notes = "Notes", folders = "Collections", volumes = "Timelines", entries = "Timeline entries"
    var id: String { rawValue }

    func symbol() -> String {
        switch self {
        case .sites: "building.2"
        case .events: "calendar"
        case .images: "photo"
        case .sources: "link"
        case .notes: "note.text"
        case .folders: "folder"
        case .volumes: "books.vertical"
        case .entries: "point.3.connected.trianglepath.dotted"
        }
    }

    func personal() -> Bool {
        switch self {
        case .notes, .folders, .volumes, .entries: true
        default: false
        }
    }
}

nonisolated enum ResearchOrder: String, CaseIterable, Codable {
    case best = "Best match", name = "Title", latest = "Newest year", earliest = "Oldest year"

    func precedes(_ a: ResearchHit, _ b: ResearchHit) -> Bool {
        switch self {
        case .best:
            if a.score != b.score { return a.score > b.score }
            if a.record.category != b.record.category { return a.record.category.priority < b.record.category.priority }
        case .name: break
        case .latest, .earliest:
            let left = a.record.sortYear(self), right = b.record.sortYear(self)
            if left != right { return self == .latest ? left > right : left < right }
        }
        let order = a.record.title.localizedStandardCompare(b.record.title)
        return order == .orderedSame ? a.id < b.id : order == .orderedAscending
    }
}

private nonisolated extension ResearchCategory {
    var priority: Int { Self.allCases.firstIndex(of: self) ?? Self.allCases.count }
}

nonisolated struct ResearchTerms: Equatable {
    private(set) var required: [String] = []
    private(set) var excluded: [String] = []

    init(_ input: String) {
        var buffer = ""
        var quoted = false
        for char in input {
            if "\"“”".contains(char) { quoted.toggle() }
            else if char.isWhitespace && !quoted {
                append(buffer)
                buffer = ""
            } else { buffer.append(char) }
        }
        append(buffer)
    }

    private mutating func append(_ raw: String) {
        let negative = raw.hasPrefix("-")
        let word = Self.indexText(negative ? String(raw.dropFirst()) : raw)
        guard !word.isEmpty else { return }
        if negative {
            if !excluded.contains(word) { excluded.append(word) }
        } else if !required.contains(word) { required.append(word) }
    }

    static func indexText(_ input: String) -> String {
        input.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
    }

    func score(_ record: ResearchRecord, any: Bool) -> Int? {
        guard !excluded.contains(where: record.contains) else { return nil }
        var score = 0
        for term in required {
            let weight = record.weight(term)
            if weight == 0 && !any { return nil }
            score += weight
        }
        if !required.isEmpty && score == 0 { return nil }
        return score
    }

    func excerpt(_ text: String, limit: Int = 150) -> String {
        let plain = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard plain.count > limit, limit > 0 else { return plain }
        let hits = required.compactMap { plain.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])?.lowerBound }
        let first = hits.min() ?? plain.startIndex
        let start = plain.index(first, offsetBy: -limit / 4, limitedBy: plain.startIndex) ?? plain.startIndex
        let end = plain.index(start, offsetBy: limit, limitedBy: plain.endIndex) ?? plain.endIndex
        return (start > plain.startIndex ? "…" : "") + plain[start..<end] + (end < plain.endIndex ? "…" : "")
    }
}

nonisolated struct ResearchQuery: Hashable, Codable {
    var text = ""
    var category: ResearchCategory?
    var siteID: String?
    var from: Int?
    var through: Int?
    var matchAny = false
    var savedOnly = false
    var personalOnly = false
    var order: ResearchOrder = .best

    func hasFilters() -> Bool {
        siteID != nil || from != nil || through != nil || savedOnly || personalOnly || matchAny
    }

    func browsing() -> Bool {
        text.trimmed().isEmpty && category == nil && !hasFilters()
    }

    func yearLabel() -> String? {
        switch (from, through) {
        case let (start?, end?): start == end ? String(start) : "\(start)–\(end)"
        case (let start?, nil): "From \(start)"
        case (nil, let end?): "Through \(end)"
        default: nil
        }
    }

    func summary(siteName: String?) -> String {
        var parts = [text.trimmed(), category?.rawValue, siteName, yearLabel()].compactMap { $0 }.filter { !$0.isEmpty }
        if savedOnly { parts.append("Bookmarked sites") }
        if personalOnly { parts.append("Personal records") }
        if matchAny { parts.append("Any term") }
        return parts.joined(separator: " · ")
    }

    func allows(_ record: ResearchRecord, bookmarks: Set<String>) -> Bool {
        if let siteID, !record.siteIDs.contains(siteID) { return false }
        if savedOnly && bookmarks.isDisjoint(with: record.siteIDs) { return false }
        if personalOnly && !record.personal { return false }
        if let from, (record.end ?? Int.min) < from { return false }
        if let through, (record.start ?? Int.max) > through { return false }
        return true
    }

    mutating func resetFilters() {
        self = ResearchQuery(text: text, category: category, order: order)
    }
}

struct SavedResearchQuery: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var query: ResearchQuery
}

struct ResearchDates {
    var from: String
    var through: String

    init(_ query: ResearchQuery) {
        from = query.from.map(String.init) ?? ""
        through = query.through.map(String.init) ?? ""
    }

    func issue() -> String? {
        for raw in [from, through] where !raw.trimmed().isEmpty {
            if ChronicleWords.year(raw) == nil { return "Enter a four-digit year, or leave the field blank." }
        }
        if let first = ChronicleWords.year(from), let last = ChronicleWords.year(through), first > last {
            return "The start year must be no later than the end year."
        }
        return nil
    }

    func apply(to query: inout ResearchQuery) {
        query.from = ChronicleWords.year(from)
        query.through = ChronicleWords.year(through)
    }
}
