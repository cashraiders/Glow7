import SwiftUI

enum ComparisonMeasure: String, CaseIterable {
    case lifespan = "Years in use", opening = "Opening year", closing = "Closing year"
    case events = "Recorded events", eventYears = "Distinct event years", gap = "Longest event gap"
    case images = "Images", imageYears = "Distinct image years", coverage = "Image span"
    case firstImage = "First image", lastImage = "Last image", inUse = "Images during use"
    case references = "History sources", publishers = "Source websites"

    func amount(_ site: LotSite) -> Int? {
        switch self {
        case .lifespan: site.span()
        case .opening: site.opened
        case .closing: site.closed
        case .events: site.events.count
        case .eventYears: Set(site.events.map(\.year)).count
        case .gap: longestGap(site)
        case .images: site.withDrawings().count
        case .imageYears: Set(site.withDrawings().map(\.year)).count
        case .coverage: imageSpan(site)
        case .firstImage: site.withDrawings().map(\.year).min()
        case .lastImage: site.withDrawings().map(\.year).max()
        case .inUse: site.withDrawings().filter { TimePhase.operating.includes(site, in: $0.year) }.count
        case .references: Set(site.sourceLinks()).count
        case .publishers: Set(site.sourceLinks().map { $0.shortHost().lowercased() }).count
        }
    }

    private func longestGap(_ site: LotSite) -> Int? {
        let dates = Set(site.events.map(\.year)).sorted()
        return zip(dates, dates.dropFirst()).map { $1 - $0 }.max()
    }

    private func imageSpan(_ site: LotSite) -> Int? {
        let years = site.withDrawings().map(\.year)
        guard let start = years.min(), let end = years.max() else { return nil }
        return end - start
    }

    func measuresYear() -> Bool {
        [.opening, .closing, .firstImage, .lastImage].contains(self)
    }

    func explanation() -> String {
        switch self {
        case .lifespan: "Years between opening and the end of original use."
        case .opening: "Calendar year in which the site opened."
        case .closing: "Calendar year when the site’s original use ended."
        case .events: "All history entries, including multiple events in the same year."
        case .eventYears: "Calendar years represented in the site history."
        case .gap: "Largest difference between successive event years. At least two dates are needed."
        case .images: "Photographs, aerial views, satellite images and plans."
        case .imageYears: "Calendar years with at least one image in any layer."
        case .coverage: "Years between the first and last images. One image covers a span of zero."
        case .firstImage: "Earliest dated image in any layer, including plans."
        case .lastImage: "Most recent dated image in any layer, including plans."
        case .inUse: "Images dated from opening through the year before closing."
        case .references: "Different web links listed as history sources."
        case .publishers: "Distinct hostnames for history sources, excluding image credits."
        }
    }

    func formatted(_ amount: Int?) -> String { amount.map(String.init) ?? "—" }

    func summary(_ pair: PairAnalysis) -> String {
        guard let a = amount(pair.a), let b = amount(pair.b) else { return "Incomplete data" }
        let difference = abs(a - b)
        if difference == 0 { return measuresYear() ? "Same year" : "Equal" }
        if measuresYear() { return "\(a < b ? "A" : "B") · \(pair.years(difference)) earlier" }
        let unit = [Self.lifespan, .gap, .coverage].contains(self) ? pair.years(difference) : String(difference)
        return "\(a > b ? "A" : "B") · \(unit) more"
    }

    func row(_ pair: PairAnalysis) -> String {
        "\(rawValue) · A \(formatted(amount(pair.a))) · B \(formatted(amount(pair.b)))"
    }
}

struct ComparisonRank: Identifiable {
    let site: LotSite
    let amount: Int
    let rank: Int
    var id: String { site.id }

    func label() -> String { "#\(rank) · \(site.name) · \(amount)" }
}

struct ComparisonRanking {
    let measure: ComparisonMeasure
    let rows: [ComparisonRank]
    let excluded: Int

    init(measure: ComparisonMeasure, sites: [LotSite]) {
        self.measure = measure
        let valid = sites.compactMap { site in measure.amount(site).map { (site, $0) } }
        excluded = sites.count - valid.count
        let sorted = valid.sorted { lhs, rhs in
            if lhs.1 == rhs.1 { return lhs.0.name.localizedStandardCompare(rhs.0.name) == .orderedAscending }
            return lhs.1 > rhs.1
        }
        var ranks = [Int: Int]()
        rows = sorted.enumerated().map { index, item in
            let rank = ranks[item.1] ?? (index + 1)
            ranks[item.1] = rank
            return ComparisonRank(site: item.0, amount: item.1, rank: rank)
        }
    }

    func position(_ site: LotSite) -> ComparisonRank? {
        rows.first { $0.site.id == site.id }
    }

    func rankText(_ site: LotSite) -> String {
        guard let row = position(site) else { return "No data" }
        let tied = rows.contains { $0.rank == row.rank && $0.id != site.id }
        return "\(tied ? "Tied " : "")#\(row.rank) of \(rows.count)"
    }

    func median() -> Double? {
        guard !rows.isEmpty else { return nil }
        return (Double(rows[(rows.count - 1) / 2].amount) + Double(rows[rows.count / 2].amount)) / 2
    }

    func medianLabel() -> String {
        guard let median = median() else { return "—" }
        return median.formatted(.number.grouping(.never).precision(.fractionLength(0...1)))
    }

    func baseline() -> Int {
        measure.measuresYear() ? (rows.last?.amount ?? 0) : 0
    }

    func fraction(at value: Double) -> Double {
        let start = Double(baseline())
        guard let maximum = rows.first?.amount, Double(maximum) > start else { return 0 }
        return min(1, max(0, (value - start) / (Double(maximum) - start)))
    }

    func comparison(_ site: LotSite) -> String? {
        guard let entry = position(site), let median = median() else { return nil }
        let delta = Double(entry.amount) - median
        if delta == 0 { return "At the median" }
        let value = abs(delta).formatted(.number.precision(.fractionLength(0...1)))
        return "\(value) \(delta > 0 ? "above" : "below") median"
    }

    func notes() -> String {
        var lines = ["Largest values first. Equal values share a rank."]
        if excluded > 0 { lines.append("Excluded for missing data · \(excluded)") }
        if measure.measuresYear() && !rows.isEmpty { lines.append("The scale starts at \(baseline()).") }
        return lines.joined(separator: " ")
    }

    func report(_ pair: PairAnalysis) -> String {
        let header = [pair.name(), measure.row(pair), measure.explanation(), "Archive median · \(medianLabel())", notes()]
        return header.joined(separator: "\n") + "\n\n" + rows.map { $0.label() }.joined(separator: "\n")
    }
}

struct ComparisonMeasures: View {
    let pair: PairAnalysis
    let archive: [LotSite]
    let replace: (LotSite, ComparisonSide) -> Void
    @State private var measure = ComparisonMeasure.lifespan
    @State private var showAll = false
    @State private var differencesOnly = false

    var body: some View {
        let ranking = ComparisonRanking(measure: measure, sites: archive)
        VStack(alignment: .leading, spacing: Gap.s16) {
            selector()
            chart(ranking)
            rankings(ranking)
            matrix()
        }
    }

    private func selector() -> some View {
        Menu {
            Picker("Measure", selection: $measure) {
                ForEach(ComparisonMeasure.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: {
            HStack {
                Text(measure.rawValue).font(Datum.heading)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
            }.frame(minHeight: Datum.minimumTarget)
        }
    }

    private func chart(_ ranking: ComparisonRanking) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            Text(measure.explanation()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            ForEach([pair.a, pair.b]) { site in valueStrip(site, ranking) }
            if let median = ranking.median() {
                Divider()
                HStack {
                    Text("Archive median").font(ArchiveType.control)
                    Spacer()
                    Text(ranking.medianLabel()).font(ArchiveType.numericHeading)
                }
                bar(ranking.fraction(at: median), tint: Ink.orange)
            }
            Text(ranking.notes()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s15).plate()
    }

    private func valueStrip(_ site: LotSite, _ ranking: ComparisonRanking) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            HStack {
                pair.side(of: site).marker()
                Text(site.name).font(ArchiveType.control)
                Spacer()
                Text(measure.formatted(ranking.position(site)?.amount)).font(ArchiveType.numericTitle)
            }
            if let row = ranking.position(site) {
                bar(ranking.fraction(at: Double(row.amount)), tint: pair.side(of: site).color())
            }
            Text([ranking.rankText(site), ranking.comparison(site)].compactMap { $0 }.joined(separator: " · "))
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.accessibilityElement(children: .combine)
    }

    private func bar(_ value: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Ink.raised)
                Capsule().fill(tint).frame(width: geo.size.width * value)
            }
        }.frame(height: 8).accessibilityHidden(true)
    }

    @ViewBuilder private func rankings(_ ranking: ComparisonRanking) -> some View {
        if !ranking.rows.isEmpty {
            DisclosureGroup(isExpanded: $showAll) {
                LazyVStack(alignment: .leading, spacing: Gap.s6) {
                    Text("Choose another site to replace A or B.").font(ArchiveType.detail).foregroundStyle(Ink.muted)
                    ForEach(ranking.rows) { row in rankRow(row) }
                    shareRanking(ranking)
                }.padding(.top, Gap.s10)
            } label: { Label("Archive ranking", systemImage: "list.number").font(ArchiveType.headline) }
        }
    }

    @ViewBuilder private func rankRow(_ row: ComparisonRank) -> some View {
        if row.id == pair.a.id || row.id == pair.b.id {
            rankedSite(row, side: pair.side(of: row.site))
        } else {
            Menu {
                ForEach(ComparisonSide.allCases) { side in
                    Button("Replace \(side.rawValue) · \(pair.site(on: side).name)") { replace(row.site, side) }
                }
            } label: { rankedSite(row, side: nil) }
        }
    }

    private func rankedSite(_ row: ComparisonRank, side: ComparisonSide?) -> some View {
        HStack(spacing: Gap.s8) {
            Text("#\(row.rank)").font(Datum.label)
            Text(row.site.name).font(ArchiveType.secondary).multilineTextAlignment(.leading)
            Spacer()
            Text(String(row.amount)).font(ArchiveType.numericHeading)
            if let side { side.marker() }
            else { Image(systemName: "ellipsis.circle").foregroundStyle(Ink.orange) }
        }.foregroundStyle(side?.color() ?? Ink.text).frame(minHeight: Datum.minimumTarget)
    }

    private func shareRanking(_ ranking: ComparisonRanking) -> some View {
        ShareLink(item: ranking.report(pair), subject: Text(measure.rawValue)) {
            Label("Share full archive ranking", systemImage: "square.and.arrow.up")
                .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func displayedMeasures() -> [ComparisonMeasure] {
        ComparisonMeasure.allCases.filter { !differencesOnly || $0.amount(pair.a) != $0.amount(pair.b) }
    }

    private func matrix() -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            LotSection(title: "All measures")
            Toggle("Hide equal values", isOn: $differencesOnly).font(ArchiveType.secondary)
            if displayedMeasures().isEmpty {
                Text("Both sites have identical values.").font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            }
            ForEach(displayedMeasures(), id: \.self) { item in measureLine(item) }
        }
    }

    private func measureLine(_ item: ComparisonMeasure) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text(item.rawValue).font(ArchiveType.headline)
            HStack(spacing: Gap.s10) {
                ForEach(ComparisonSide.allCases) { side in
                    side.marker()
                    Text(item.formatted(item.amount(pair.site(on: side)))).font(ArchiveType.numericHeading)
                    if side == .first { Spacer() }
                }
            }
            Text(item.summary(pair)).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s14).plate().accessibilityElement(children: .combine)
    }
}
