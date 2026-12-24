import Foundation

nonisolated struct AtlasReading: Identifiable {
    let pin: AtlasPin
    let meters: Double
    let bearing: Double?
    var id: String { pin.id }
    var direction: AtlasDirection? { bearing.map(AtlasDirection.sector) }

    init(_ pin: AtlasPin, from reference: AtlasPin) {
        self.pin = pin
        meters = reference.point.distance(to: pin.point)
        bearing = reference.point.bearing(to: pin.point)
    }

    func relativeText(_ units: AtlasUnits) -> String {
        var words = [units.label(meters)]
        if let bearing { words.append(AtlasDirection.label(bearing)) }
        return words.joined(separator: " · ")
    }

    func spokenText(_ units: AtlasUnits) -> String {
        var words = [units.label(meters)]
        if let direction { words.append(direction.spoken()) }
        return words.joined(separator: ", ")
    }

    func nearer(than other: Self) -> Bool {
        meters == other.meters ? pin.comesBefore(other.pin) : meters < other.meters
    }
}

nonisolated enum AtlasSort: String, CaseIterable, Identifiable {
    case near = "Nearest", far = "Farthest", name = "Name", opening = "First opened", closing = "Last closed"
    var id: String { rawValue }

    func precedes(_ a: AtlasReading, _ b: AtlasReading) -> Bool {
        switch self {
        case .near: return a.nearer(than: b)
        case .far where a.meters != b.meters: return a.meters > b.meters
        case .opening where a.pin.site.opened != b.pin.site.opened: return a.pin.site.opened < b.pin.site.opened
        case .closing where a.pin.site.closed != b.pin.site.closed: return a.pin.site.closed > b.pin.site.closed
        default: return a.pin.comesBefore(b.pin)
        }
    }

    func symbol() -> String {
        switch self {
        case .near: "smallcircle.filled.circle"
        case .far: "arrow.up.left.and.arrow.down.right"
        case .name: "textformat.abc"
        case .opening: "clock"
        case .closing: "calendar"
        }
    }
}

nonisolated enum AtlasScope: String, CaseIterable, Identifiable {
    case all = "All sites", saved = "Bookmarks", own = "My sites", noted = "With notes", route = "On route"
    var id: String { rawValue }

    func symbol() -> String {
        switch self {
        case .all: "globe.americas"
        case .saved: "bookmark"
        case .own: "person"
        case .noted: "note.text"
        case .route: "point.topleft.down.to.point.bottomright.curvepath"
        }
    }
}

nonisolated struct AtlasMembership {
    var saved = Set<String>()
    var noted = Set<String>()
    var route = Set<String>()

    func includes(_ site: LotSite, in scope: AtlasScope) -> Bool {
        switch scope {
        case .all: true
        case .saved: saved.contains(site.id)
        case .own: site.owned()
        case .noted: noted.contains(site.id)
        case .route: route.contains(site.id)
        }
    }
}

nonisolated struct AtlasQuery: Equatable {
    var text = ""
    var scope = AtlasScope.all
    var order = AtlasSort.near
    var region: String?
    var city: String?
    var kind: LotKind?
    var status: LotStatus?
    var radius: Double?
    var direction: AtlasDirection?
    var activeYear: Int?

    func activeCount() -> Int {
        let flags = [scope != .all, region != nil, city != nil, kind != nil, status != nil,
                     radius != nil, direction != nil, activeYear != nil]
        return flags.filter { $0 }.count
    }

    func accepts(_ pin: AtlasPin, in membership: AtlasMembership, words: [String]) -> Bool {
        let site = pin.site
        if let region, region != pin.regionLabel() { return false }
        if let city, city != pin.cityLabel() { return false }
        if let kind, kind != site.kind { return false }
        if let status, status != site.status { return false }
        if let year = activeYear, year < site.opened || year >= site.closed { return false }
        return membership.includes(site, in: scope) && site.matches(words)
    }

    func withinRange(_ reading: AtlasReading) -> Bool {
        if let radius, reading.meters > radius { return false }
        if let direction, reading.direction != direction { return false }
        return true
    }

    mutating func clearRules() {
        self = Self(text: text, order: order)
    }

    mutating func selectRegion(_ name: String?) {
        region = name
        city = nil
    }

    mutating func focus(_ group: AtlasGroup) {
        switch group.grouping {
        case .region: selectRegion(group.name)
        case .city: city = group.name
        }
    }

    func labels(units: AtlasUnits) -> [String] {
        var labels = [String]()
        if scope != .all { labels.append(scope.rawValue) }
        if let city { labels.append(city) }
        else if let region { labels.append(region) }
        if let kind { labels.append(kind.label()) }
        if let status { labels.append(status.description()) }
        if let year = activeYear { labels.append("In use in \(year)") }
        if let radius { labels.append("Within " + units.label(radius)) }
        if let direction { labels.append(direction.spoken()) }
        return labels
    }
}

nonisolated struct AtlasIndex {
    let pins: [AtlasPin]
    let missing: [LotSite]
    private let byID: [String: AtlasPin]

    init(sites: [LotSite]) {
        var byID: [String: AtlasPin] = [:]
        var missing: [LotSite] = []
        for site in sites {
            if let pin = AtlasPin(site) { byID[site.id] = pin }
            else { missing.append(site) }
        }
        self.byID = byID
        self.pins = byID.values.sorted { $0.comesBefore($1) }
        self.missing = missing
    }

    func pin(_ id: String?) -> AtlasPin? {
        id.flatMap { byID[$0] }
    }

    func ordered(_ ids: [String]) -> [AtlasPin] {
        var seen = Set<String>()
        return ids.compactMap { seen.insert($0).inserted ? pin($0) : nil }
    }

    func origin(_ preferred: String?) -> AtlasPin? {
        pin(preferred) ?? pin("central") ?? pins.first
    }

    func regions() -> [String] {
        Set(pins.map { $0.regionLabel() }).sorted()
    }

    func cities(in region: String?) -> [String] {
        let selected = pins.filter { region == nil || $0.regionLabel() == region }
        return Set(selected.map { $0.cityLabel() }).sorted()
    }

    func years() -> ClosedRange<Int>? {
        guard let start = pins.map({ $0.site.opened }).min(),
              let end = pins.map({ $0.site.closed }).max(), start < end else { return nil }
        return start...(end - 1)
    }

    func results(_ query: AtlasQuery, from origin: AtlasPin, membership: AtlasMembership) -> [AtlasReading] {
        let words = query.text.searchWords()
        return pins.compactMap { pin in
            guard query.accepts(pin, in: membership, words: words) else { return nil }
            let reading = AtlasReading(pin, from: origin)
            return query.withinRange(reading) ? reading : nil
        }.sorted(by: query.order.precedes)
    }

    func suggestedRadii(from origin: AtlasPin, units: AtlasUnits) -> [Double] {
        let maximum = pins.map { units.displayValue(origin.point.distance(to: $0.point)) }.max() ?? 0
        let steps: [Double] = [1, 5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 15000]
        let end = steps.first { $0 >= maximum } ?? 25000
        return steps.filter { $0 <= end }.map(units.meters)
    }

    func closest(to point: AtlasPoint, excluding ids: Set<String>) -> AtlasPin? {
        pins.filter { !ids.contains($0.id) }.min {
            point.distance(to: $0.point) < point.distance(to: $1.point)
        }
    }

    func matching(_ text: String, excluding ids: Set<String> = []) -> [AtlasPin] {
        let words = text.searchWords()
        return pins.filter { !ids.contains($0.id) && $0.site.matches(words) }
    }
}

nonisolated enum AtlasGrouping: String, CaseIterable, Identifiable {
    case region = "Regions", city = "Cities"
    var id: String { rawValue }

    func name(_ pin: AtlasPin) -> String {
        switch self {
        case .region: pin.regionLabel()
        case .city: pin.cityLabel()
        }
    }

    func groups(_ matches: [AtlasReading]) -> [AtlasGroup] {
        Dictionary(grouping: matches) { name($0.pin) }.map {
            AtlasGroup(grouping: self, name: $0.key, readings: $0.value)
        }.sorted { $0.precedes($1) }
    }
}

nonisolated struct AtlasGroup: Identifiable {
    let grouping: AtlasGrouping
    let name: String
    let readings: [AtlasReading]
    var id: String { grouping.rawValue + ":" + name }

    func precedes(_ other: Self) -> Bool {
        if readings.count != other.readings.count { return readings.count > other.readings.count }
        return name.localizedStandardCompare(other.name) == .orderedAscending
    }

    func historicalRange() -> String? {
        guard let first = readings.map({ $0.pin.site.opened }).min(),
              let last = readings.map({ $0.pin.site.closed }).max() else { return nil }
        return "\(first)–\(last)"
    }

    func distanceRange(_ units: AtlasUnits) -> String? {
        let distances = readings.map(\.meters)
        guard let lo = distances.min(), let hi = distances.max() else { return nil }
        let start = units.label(lo)
        let end = units.label(hi)
        return start == end ? start : "\(start) – \(end)"
    }

    func breakdown() -> [(kind: LotKind, count: Int)] {
        let groups = Dictionary(grouping: readings) { $0.pin.site.kind }
        return LotKind.allCases.compactMap { kind in
            guard let count = groups[kind]?.count else { return nil }
            return (kind, count)
        }
    }

    func percentage(of total: Int) -> String {
        guard total > 0 else { return "0%" }
        return (Double(readings.count) / Double(total)).formatted(.percent.precision(.fractionLength(0)))
    }
}
