import Foundation

nonisolated enum ImageSearchField: String, CaseIterable, Identifiable {
    case anywhere = "All fields", caption = "Caption", creator = "Author", site = "Site & place"
    case credit = "License & source", file = "File name"
    var id: String { rawValue }

    func hint() -> String {
        switch self {
        case .anywhere: "Caption, site, author or year"
        case .caption: "Words in captions"
        case .creator: "Person or organization"
        case .site: "Site, city or state"
        case .credit: "License or web address"
        case .file: "Image file name"
        }
    }

    func text(for item: IndexedPhoto) -> String {
        let photo = item.photo
        switch self {
        case .anywhere:
            let content = [photo.yearLabel(), item.medium.rawValue, item.site.typeName(), item.period().rawValue]
            let fields: [ImageSearchField] = [.caption, .creator, .site, .credit, .file]
            return (content + fields.map { $0.text(for: item) }).joined(separator: "\n")
        case .caption: return photo.caption
        case .creator: return photo.author
        case .site: return [item.site.name, item.site.city, item.site.state].joined(separator: " ")
        case .credit: return [photo.license, photo.source, photo.licenseURL ?? ""].joined(separator: "\n")
        case .file: return photo.file
        }
    }
}

nonisolated struct ImageSearch {
    let field: ImageSearchField
    private var required: [String] = []
    private var excluded: [String] = []

    init(_ input: String, field: ImageSearchField) {
        self.field = field
        for word in Self.terms(input) {
            if word.hasPrefix("-"), word.count > 1 { excluded.append(String(word.dropFirst())) }
            else { required.append(word) }
        }
    }

    /// Keep a phrase intact while typing, even before the closing quote is entered.
    private static func terms(_ input: String) -> [String] {
        var result: [String] = [], buffer = ""
        var quoting = false
        for char in input {
            if "\"“”".contains(char) { quoting.toggle() }
            else if char.isWhitespace && !quoting {
                if !buffer.isEmpty { result.append(buffer); buffer = "" }
            } else { buffer.append(char) }
        }
        if !buffer.isEmpty { result.append(buffer) }
        return result
    }

    func matches(_ item: IndexedPhoto) -> Bool {
        guard !required.isEmpty || !excluded.isEmpty else { return true }
        let text = field.text(for: item)
        return text.containsWords(required) && !excluded.contains(where: text.localizedStandardContains)
    }
}

/// A snapshot of private library membership. Never include these sets in a citation.
nonisolated struct ImageLibraryMarks {
    var saved = Set<String>()
    var savedSites = Set<String>()
    var annotated = Set<String>()
}

nonisolated enum ImageScope: String, CaseIterable, Identifiable {
    case all = "All images", saved = "Saved images", sites = "Saved sites", noted = "With notes"
    case personal = "My sites", builtIn = "Built-in archive"
    var id: String { rawValue }

    func icon() -> String {
        switch self {
        case .all: "photo.stack"
        case .saved: "bookmark.fill"
        case .sites: "building.2"
        case .noted: "note.text"
        case .personal: "person"
        case .builtIn: "archivebox"
        }
    }

    func matches(_ item: IndexedPhoto, marks: ImageLibraryMarks) -> Bool {
        switch self {
        case .all: true
        case .saved: marks.saved.contains(item.id)
        case .sites: marks.savedSites.contains(item.site.id)
        case .noted: marks.annotated.contains(item.id)
        case .personal: item.site.owned()
        case .builtIn: !item.site.owned()
        }
    }
}

nonisolated enum ImageOrder: String, CaseIterable, Identifiable {
    case oldest = "Oldest first", newest = "Newest first", site = "Site name", author = "Author"
    case layer = "Image type", close = "Closest to closing", size = "Largest pixel count"
    var id: String { rawValue }

    func sorted(_ images: [IndexedPhoto], audit: ImageAudit) -> [IndexedPhoto] {
        images.sorted { a, b in
            let comparison = compare(a, b, audit: audit)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            if a.photo.year != b.photo.year { return a.photo.year < b.photo.year }
            let site = a.site.name.localizedStandardCompare(b.site.name)
            return site == .orderedSame ? a.id < b.id : site == .orderedAscending
        }
    }

    private func compare(_ a: IndexedPhoto, _ b: IndexedPhoto, audit: ImageAudit) -> ComparisonResult {
        switch self {
        case .oldest: relative(a.photo.year, b.photo.year)
        case .newest: relative(b.photo.year, a.photo.year)
        case .site: a.site.name.localizedStandardCompare(b.site.name)
        case .author: a.photo.author.localizedStandardCompare(b.photo.author)
        case .layer: a.medium.rawValue.localizedStandardCompare(b.medium.rawValue)
        case .close: relative(abs(a.photo.year - a.site.closed), abs(b.photo.year - b.site.closed))
        case .size: relative(pixels(b, audit), pixels(a, audit))
        }
    }

    private func pixels(_ item: IndexedPhoto, _ audit: ImageAudit) -> Int {
        guard let header = audit.headers?[item.id] else { return 0 }
        return header.width * header.height
    }

    private func relative(_ a: Int, _ b: Int) -> ComparisonResult {
        if a == b { return .orderedSame }
        return a < b ? .orderedAscending : .orderedDescending
    }
}

nonisolated struct ImageFacetValue: Identifiable, Hashable {
    let id: String
    let title: String

    init(_ name: String?, key: String? = nil, fallback: String = "Unlisted") {
        let cleaned = name?.trimmed() ?? ""
        title = cleaned.isEmpty ? fallback : cleaned
        id = key ?? cleaned
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

nonisolated enum ImageFacet: String, CaseIterable, Identifiable {
    case medium = "Image type", site = "Site", creator = "Author", license = "License", host = "Source"
    case year = "Year", decade = "Decade", period = "Site history", shape = "Orientation"
    case city = "City", kind = "Site type"
    var id: String { rawValue }

    func icon() -> String {
        switch self {
        case .medium: "square.stack.3d.up"
        case .site: "building.2"
        case .creator: "person.2"
        case .license: "doc.text"
        case .host: "link"
        case .year: "calendar"
        case .decade: "calendar.badge.clock"
        case .period: "clock"
        case .shape: "rectangle.portrait.rotate"
        case .city: "mappin.and.ellipse"
        case .kind: "square.grid.2x2"
        }
    }

    func value(_ image: IndexedPhoto, audit: ImageAudit) -> ImageFacetValue {
        switch self {
        case .medium: ImageFacetValue(image.medium.rawValue)
        case .site: ImageFacetValue(image.site.name, key: image.site.id)
        case .creator: ImageFacetValue(image.photo.author)
        case .license: ImageFacetValue(image.photo.license)
        case .host: ImageFacetValue(image.sourceHost(), fallback: "No web source")
        case .year: ImageFacetValue(image.photo.yearLabel())
        case .decade: ImageFacetValue("\(image.photo.year / 10 * 10)s")
        case .period: ImageFacetValue(image.period().rawValue)
        case .shape: ImageFacetValue(audit.headers?[image.id]?.orientation(), fallback: "Unknown")
        case .city: ImageFacetValue(image.site.place())
        case .kind: ImageFacetValue(image.site.typeName())
        }
    }

    func available(_ audit: ImageAudit) -> Bool { self != .shape || audit.headers != nil }

    func groups(_ images: [IndexedPhoto], audit: ImageAudit) -> [ImageGroup] {
        let buckets = Dictionary(grouping: images) { value($0, audit: audit) }
        return buckets.map { ImageGroup(value: $0.key, images: $0.value) }.sorted { $0.precedes($1) }
    }
}

nonisolated struct ImageGroup: Identifiable {
    let value: ImageFacetValue
    let images: [IndexedPhoto]
    var id: String { value.id }

    func precedes(_ other: ImageGroup) -> Bool {
        let order = value.title.localizedStandardCompare(other.value.title)
        return order == .orderedSame ? id < other.id : order == .orderedAscending
    }

    func fraction(of count: Int) -> Double { Double(images.count) / Double(max(1, count)) }
}

nonisolated struct ImageCatalog {
    let images: [IndexedPhoto]
    let marks: ImageLibraryMarks
    let audit: ImageAudit

    init(images: [IndexedPhoto], marks: ImageLibraryMarks = .init(), headers: [String: ImageHeader]? = nil) {
        self.images = images
        self.marks = marks
        self.audit = ImageAudit(images: images, headers: headers)
    }

    func years() -> [Int] { Set(images.map(\.photo.year)).sorted() }

    func lookup(_ id: String) -> IndexedPhoto? { images.first { $0.id == id } }

    func options(_ facet: ImageFacet, filter: ImageFilter) -> [ImageGroup] {
        // Count alternatives against the other filters, so a selected author never hides the others.
        var base = filter
        base.clear(facet)
        let groups = facet.groups(base.matches(self), audit: audit)
        let existing = Set(groups.map(\.value))
        let missing = filter.values(facet).subtracting(existing).map { ImageGroup(value: $0, images: []) }
        return (groups + missing).sorted { $0.precedes($1) }
    }
}

nonisolated struct ImageFilter: Equatable {
    var search = ""
    var field = ImageSearchField.anywhere
    var scope = ImageScope.all
    var from: Int?
    var through: Int?
    var finding: ImageFinding?
    private var filters: [ImageFacet: Set<ImageFacetValue>] = [:]

    func matches(_ catalog: ImageCatalog) -> [IndexedPhoto] {
        let terms = ImageSearch(search, field: field)
        return catalog.images.filter { item in
            scope.matches(item, marks: catalog.marks) && includesYear(item.photo.year)
            && matchesAudit(item, catalog.audit) && matchesFacets(item, catalog.audit) && terms.matches(item)
        }
    }

    private func includesYear(_ year: Int) -> Bool {
        (from ?? year) <= year && (through ?? year) >= year
    }

    private func matchesAudit(_ item: IndexedPhoto, _ audit: ImageAudit) -> Bool {
        guard let finding else { return true }
        return audit.findings(item).contains(finding)
    }

    private func matchesFacets(_ item: IndexedPhoto, _ audit: ImageAudit) -> Bool {
        filters.allSatisfy { facet, choices in choices.contains(facet.value(item, audit: audit)) }
    }

    func values(_ facet: ImageFacet) -> Set<ImageFacetValue> { filters[facet] ?? [] }

    func active() -> [ImageFacet] { ImageFacet.allCases.filter { filters[$0] != nil } }

    func count() -> Int {
        filters.count + (scope == .all ? 0 : 1) + (dateLabel() == nil ? 0 : 1) + (finding == nil ? 0 : 1)
    }

    func dateLabel() -> String? {
        switch (from, through) {
        case let (.some(a), .some(b)): a == b ? String(a) : "\(a)–\(b)"
        case let (.some(a), .none): "From \(a)"
        case let (.none, .some(b)): "Through \(b)"
        default: nil
        }
    }

    func summary(_ facet: ImageFacet) -> String {
        let choices = values(facet)
        guard let first = choices.first else { return "Any" }
        return choices.count == 1 ? first.title : "\(choices.count) selected"
    }

    mutating func setFrom(_ start: Int?) {
        from = start
        if let start, let through, start > through { self.through = start }
    }

    mutating func setThrough(_ end: Int?) {
        through = end
        if let end, let from, end < from { self.from = end }
    }

    mutating func clearYears() {
        from = nil
        through = nil
    }

    mutating func clear(_ facet: ImageFacet) { filters[facet] = nil }

    mutating func toggle(_ choice: ImageFacetValue, for facet: ImageFacet) {
        if filters[facet]?.remove(choice) == nil { filters[facet, default: []].insert(choice) }
        if filters[facet]?.isEmpty == true { clear(facet) }
    }

    mutating func narrow(to choice: ImageFacetValue, for facet: ImageFacet) {
        filters[facet] = [choice]
    }

    mutating func resetFilters() {
        scope = .all
        finding = nil
        clearYears()
        filters.removeAll()
    }
}
