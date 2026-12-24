import Foundation

enum CensusDimension: String, CaseIterable {
    case use = "Site type", status = "Status", state = "Region", city = "City"
    case opened = "Opening decade", closed = "Closing decade", length = "Years in use"

    func key(_ site: LotSite) -> String {
        switch self {
        case .use: site.typeName()
        case .status: site.status.description()
        case .state: site.state.trimmed().isEmpty ? "Unspecified" : site.state.trimmed().uppercased()
        case .city: site.place()
        case .opened: "\(site.opened / 10 * 10)s"
        case .closed: "\(site.closed / 10 * 10)s"
        case .length: lifespanGroup(site.span())
        }
    }

    private func lifespanGroup(_ span: Int) -> String {
        switch span {
        case ..<25: "0–24 years"
        case ..<50: "25–49 years"
        case ..<75: "50–74 years"
        case ..<100: "75–99 years"
        default: "100+ years"
        }
    }

    func groups(_ sites: [LotSite]) -> [CensusGroup] {
        let sections = Dictionary(grouping: sites, by: key)
        return sections.map { CensusGroup(label: $0.key, sites: $0.value) }.sorted { $0.before($1) }
    }
}

enum CensusMetric: String, CaseIterable {
    case sites = "Site count", events = "Events", images = "Images", sources = "Unique sources"
    case years = "Total years in use", typical = "Median years in use"

    func value(_ sites: [LotSite]) -> Double {
        switch self {
        case .sites: Double(sites.count)
        case .events: Double(sites.reduce(0) { $0 + $1.events.count })
        case .images: Double(sites.reduce(0) { $0 + $1.withDrawings().count })
        case .sources: Double(Set(sites.flatMap { $0.sourceLinks() }).count)
        case .years: Double(sites.reduce(0) { $0 + $1.span() })
        case .typical: median(sites.map { $0.span() })
        }
    }

    private func median(_ values: [Int]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return (Double(sorted[sorted.count / 2]) + Double(sorted[(sorted.count - 1) / 2])) / 2
    }

    func definition() -> String {
        switch self {
        case .sites: "Each site counts once."
        case .events: "All recorded milestones, including those outside the original operating period."
        case .images: "Photographs, aerial and satellite views, and drawings."
        case .sources: "Distinct history links within each group. A link can appear in more than one group."
        case .years: "Years from opening to closure, added across sites. Overlapping periods count separately."
        case .typical: "Middle value of the operating spans. An even group uses the mean of the two middle spans."
        }
    }

    func formatted(_ amount: Double) -> String {
        amount.formatted(.number.precision(.fractionLength(0...1)))
    }

    func additive() -> Bool { self != .typical && self != .sources }
}

struct CensusGroup: Identifiable {
    let label: String
    let sites: [LotSite]
    var id: String { label }

    func before(_ other: Self) -> Bool {
        label.localizedStandardCompare(other.label) == .orderedAscending
    }

    func period() -> String {
        guard let first = sites.map(\.opened).min(), let last = sites.map(\.closed).max() else { return "No dates" }
        return "\(first)–\(last)"
    }

    func share(_ total: Double, value: Double) -> String? {
        guard total > 0 else { return nil }
        return (value / total).formatted(.percent.precision(.fractionLength(0...1)))
    }
}

struct CensusBar: Identifiable {
    let group: CensusGroup
    let amount: Double
    let share: String?
    var id: String { group.id }

    func proportion(_ maximum: Double) -> Double {
        maximum > 0 ? amount / maximum : 0
    }

    func label(_ metric: CensusMetric) -> String {
        [metric.formatted(amount), share].compactMap { $0 }.joined(separator: " · ")
    }
}

struct CensusDistribution {
    let dimension: CensusDimension
    let metric: CensusMetric
    let total: Double
    let bars: [CensusBar]
    let maximum: Double

    init(sites: [LotSite], dimension: CensusDimension, metric: CensusMetric) {
        self.dimension = dimension
        self.metric = metric
        let full = metric.value(sites)
        total = full
        bars = dimension.groups(sites).map { group in
            let amount = metric.value(group.sites)
            let share = metric.additive() ? group.share(full, value: amount) : nil
            return CensusBar(group: group, amount: amount, share: share)
        }
        maximum = bars.map(\.amount).max() ?? 0
    }

    func ordered(_ ranked: Bool) -> [CensusBar] {
        ranked ? bars.sorted { $0.amount > $1.amount } : bars
    }

    func caption() -> String {
        let heading = metric == .typical ? "Overall median" : metric.rawValue
        return "\(heading) · \(metric.formatted(total))"
    }

    func rows() -> [[String]] {
        let header = [dimension.rawValue, metric.rawValue, "Share", "Site names"]
        return [header] + bars.map { bar in
            [bar.group.label, String(bar.amount), bar.share ?? "", bar.group.sites.map(\.name).joined(separator: "\n")]
        }
    }
}

enum CensusTrend: String, CaseIterable {
    case opening = "Openings", closing = "Closures", active = "In use", events = "Events", images = "Images"

    func explanation() -> String {
        switch self {
        case .opening: "Sites that opened in each period."
        case .closing: "Sites that ended their original use in each period."
        case .active: "Sites in original use at the end of at least one year in each period. A site may span multiple periods."
        case .events: "Events by the year they took place. Events in the same year count separately."
        case .images: "Dated images across all layers, including drawings."
        }
    }

    func years(_ site: LotSite) -> [Int] {
        switch self {
        case .opening: [site.opened]
        case .closing: [site.closed]
        case .active: site.closed > site.opened ? [site.opened, site.closed - 1] : []
        case .events: site.events.map(\.year)
        case .images: site.withDrawings().map(\.year)
        }
    }

    func periods(_ site: LotSite, length: Int) -> [Int: Int] {
        let starts = years(site).map { $0 / length * length }
        if self == .active, let first = starts.first, let last = starts.last {
            let keys = stride(from: first, through: last, by: length)
            return Dictionary(uniqueKeysWithValues: keys.map { ($0, 1) })
        }
        return starts.reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }
}

struct CensusPeriod: Identifiable {
    let first: Int
    let length: Int
    var count = 0
    var sites = [LotSite]()
    var id: Int { first }

    func title() -> String {
        length == 1 ? String(first) : "\(first)–\(first + length - 1)"
    }

    func change(from prior: Self?) -> String? {
        guard let prior, prior.first + length == first else { return nil }
        let difference = count - prior.count
        if difference == 0 { return "Unchanged" }
        return difference > 0 ? "+\(difference)" : "−\(abs(difference))"
    }

    func includes(_ year: Int) -> Bool { year >= first && year < first + length }
}

struct CensusSeries {
    let trend: CensusTrend
    let periods: [CensusPeriod]
    let peak: Int

    init(sites: [LotSite], trend: CensusTrend, years: Int) {
        self.trend = trend
        let length = max(1, years)
        var buckets: [Int: CensusPeriod] = [:]
        for site in sites {
            for (key, count) in trend.periods(site, length: length) {
                buckets[key, default: CensusPeriod(first: key, length: length)].count += count
                buckets[key]?.sites.append(site)
            }
        }
        // Keep zero periods so changes always refer to the preceding period.
        let first = buckets.keys.min() ?? 1, last = buckets.keys.max() ?? 0
        periods = stride(from: first, through: last, by: length).map {
            buckets[$0] ?? CensusPeriod(first: $0, length: length)
        }
        peak = periods.map(\.count).max() ?? 0
    }

    func busiest() -> [CensusPeriod] {
        periods.filter { $0.count == peak }
    }

    func caption() -> String {
        let tied = busiest()
        guard let first = tied.first else { return "No dated records" }
        let suffix = tied.count == 1 ? "" : " and \(tied.count - 1) more"
        return "Peak · \(peak) in \(first.title())\(suffix)"
    }

    func previous(_ period: CensusPeriod) -> CensusPeriod? {
        guard let first = periods.first else { return nil }
        let index = (period.first - first.first) / period.length - 1
        return periods.indices.contains(index) ? periods[index] : nil
    }

    func rows() -> [[String]] {
        [["Period", trend.rawValue, "Change", "Site names"]] + periods.map { period in
            [period.title(), String(period.count), period.change(from: previous(period)) ?? "",
             period.sites.map(\.name).joined(separator: "\n")]
        }
    }
}
