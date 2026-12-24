import Foundation

/// A mark is either a calendar year or a signed number of years from a
/// milestone. Retain the original years when presenting aligned observations.
enum ComparisonAxis: String, CaseIterable {
    case calendar = "Calendar", opening = "Opening", closing = "Closing"

    func origin(_ site: LotSite) -> Int {
        switch self {
        case .calendar: 0
        case .opening: site.opened
        case .closing: site.closed
        }
    }

    func mark(_ year: Int, for site: LotSite) -> Int { year - origin(site) }

    func year(at mark: Int, for site: LotSite) -> Int { origin(site) + mark }

    func shortLabel(_ mark: Int) -> String {
        if self == .calendar { return String(mark) }
        return mark > 0 ? "+\(mark)" : String(mark)
    }

    func caption(_ mark: Int) -> String {
        guard self != .calendar else { return "End of \(mark)" }
        let milestone = rawValue.lowercased()
        if mark == 0 { return "\(rawValue) year" }
        let count = abs(mark)
        return "\(count) \(count == 1 ? "year" : "years") \(mark > 0 ? "after" : "before") \(milestone)"
    }

    func explanation() -> String {
        switch self {
        case .calendar: "Read both records at the end of the same year."
        case .opening: "Match sites at the same age. Zero is each site’s opening year."
        case .closing: "Match time before or after original use ended. Zero is each site’s closing year."
        }
    }

    func marks(for site: LotSite) -> [Int] {
        let dates = [site.opened, site.closed] + site.events.map(\.year) + site.withDrawings().map(\.year)
        return dates.map { mark($0, for: site) }
    }
}

struct ComparisonScale {
    let pair: PairAnalysis
    let axis: ComparisonAxis
    let stops: [Int]
    let domain: ClosedRange<Int>

    init(_ pair: PairAnalysis, axis: ComparisonAxis) {
        self.pair = pair
        self.axis = axis
        stops = Set(axis.marks(for: pair.a) + axis.marks(for: pair.b)).sorted()
        let start = stops.first ?? 0
        domain = start...max(start + 1, stops.last ?? start)
    }

    func initial() -> Int {
        axis == .calendar ? pair.commonStart() : 0
    }

    func clamped(_ mark: Int) -> Int { min(domain.upperBound, max(domain.lowerBound, mark)) }

    func offset(_ mark: Int) -> CGFloat {
        CGFloat(clamped(mark) - domain.lowerBound) / CGFloat(domain.upperBound - domain.lowerBound)
    }

    func fraction(_ year: Int, for site: LotSite) -> CGFloat { offset(axis.mark(year, for: site)) }

    func change(from mark: Int, forward: Bool) -> Int? {
        forward ? stops.first { $0 > mark } : stops.last { $0 < mark }
    }

    func nearest(to mark: Int) -> Int {
        stops.min { abs($0 - mark) < abs($1 - mark) } ?? initial()
    }

    func label(at mark: Int) -> String {
        let records = [pair.a, pair.b].compactMap { site -> String? in
            let titles = details(site, at: mark)
            guard !titles.isEmpty else { return nil }
            return pair.side(of: site).rawValue + " · " + titles.joined(separator: ", ")
        }
        return ([axis.shortLabel(mark)] + records).joined(separator: "   ")
    }

    private func details(_ site: LotSite, at mark: Int) -> [String] {
        let date = axis.year(at: mark, for: site)
        var details = [String]()
        if site.opened == date { details.append("Opened") }
        if site.closed == date { details.append("Closed") }
        if site.events.contains(where: { $0.year == date }) { details.append("Event") }
        if site.withDrawings().contains(where: { $0.year == date }) { details.append("Image") }
        return details
    }

    func snapshots(_ mark: Int) -> [ComparisonSnapshot] {
        [pair.a, pair.b].map { ComparisonSnapshot(site: $0, year: axis.year(at: mark, for: $0)) }
    }

    func snapshotReport(at mark: Int) -> String {
        let text = snapshots(mark).map { $0.report() }
        return ([pair.name(), axis.caption(mark), axis.explanation()] + text).joined(separator: "\n\n")
    }
}

struct ComparisonSnapshot: Identifiable {
    let site: LotSite
    let year: Int
    var id: String { site.id }

    func phase() -> TimePhase {
        TimePhase.allCases.first { $0.includes(site, in: year) } ?? .future
    }

    func elapsed() -> String {
        let origin = phase() == .closed ? ComparisonAxis.closing : ComparisonAxis.opening
        return origin.caption(origin.mark(year, for: site))
    }

    func exactEvents() -> [LotEvent] { site.events.filter { $0.year == year } }

    func nearestEvent() -> LotEvent? {
        site.events.min { lhs, rhs in
            let left = abs(lhs.year - year), right = abs(rhs.year - year)
            return left == right ? lhs.year < rhs.year : left < right
        }
    }

    func evidence() -> String? {
        let exact = exactEvents()
        if !exact.isEmpty { return exact.map(\.title).joined(separator: " · ") }
        guard let nearest = nearestEvent() else { return nil }
        return "Nearest event · \(nearest.summary())"
    }

    func report() -> String {
        [site.name, "\(year) · \(phase().rawValue) · \(elapsed())", evidence()].compactMap { $0 }.joined(separator: "\n")
    }
}

enum ComparisonEventScope: String, CaseIterable {
    case all = "All phases", during = "Original use", later = "From closure", illustrated = "With images"

    func accepts(_ moment: LensMoment) -> Bool {
        switch self {
        case .all: true
        case .during: TimePhase.operating.includes(moment.site, in: moment.event.year)
        case .later: moment.event.year >= moment.site.closed
        case .illustrated: !moment.illustrations().isEmpty
        }
    }
}

extension LensMoment {
    static func indexed(_ site: LotSite) -> [LensMoment] {
        site.events.enumerated().map { LensMoment(site: site, event: $0.element, index: $0.offset) }
    }

    func illustrations() -> [LotPhoto] { site.withDrawings().filter { $0.year == event.year } }

    func matchesComparison(_ words: [String]) -> Bool {
        [site.name, site.place(), event.summary(), event.detail].joined(separator: " ").containsWords(words)
    }

    func excerpt() -> String {
        "\(site.name) · \(event.summary())\n\(event.detail)"
    }
}

struct ComparisonMomentGroup: Identifiable {
    let id: Int
    let moments: [LensMoment]

    func coversBoth() -> Bool { Set(moments.map(\.site.id)).count == 2 }

    func report(_ axis: ComparisonAxis) -> String {
        ([axis.caption(id)] + moments.map { $0.excerpt() }).joined(separator: "\n")
    }
}

struct ComparisonEvents {
    var search = ""
    var scope = ComparisonEventScope.all
    var bothOnly = false
    var newestFirst = false

    func filtered() -> Bool { !search.trimmed().isEmpty || scope != .all || bothOnly }

    /// Retain the paired context when only one side matches the query. Scope
    /// constrains individual events, search narrows whole aligned groups.
    func groups(_ pair: PairAnalysis, axis: ComparisonAxis) -> [ComparisonMomentGroup] {
        let moments = [pair.a, pair.b].flatMap { LensMoment.indexed($0) }.filter(scope.accepts)
        let buckets = Dictionary(grouping: moments) { axis.mark($0.event.year, for: $0.site) }
        let words = search.searchWords()
        return buckets.compactMap { mark, entries -> ComparisonMomentGroup? in
            let group = ComparisonMomentGroup(id: mark, moments: entries)
            if bothOnly && !group.coversBoth() { return nil }
            guard words.isEmpty || entries.contains(where: { $0.matchesComparison(words) }) else { return nil }
            return group
        }.sorted { newestFirst ? $0.id > $1.id : $0.id < $1.id }
    }

    func report(_ pair: PairAnalysis, axis: ComparisonAxis, groups: [ComparisonMomentGroup]) -> String {
        var sections = [pair.name(), axis.explanation(), scope.rawValue]
        if bothOnly { sections.append("Only dates represented in both records") }
        return (sections + groups.map { $0.report(axis) }).joined(separator: "\n\n")
    }

    mutating func clear() {
        search = ""
        scope = .all
        bothOnly = false
    }
}
