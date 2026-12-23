import SwiftUI

struct PairAnalysis {
    let a: LotSite
    let b: LotSite

    func commonStart() -> Int { max(a.opened, b.opened) }
    func commonEnd() -> Int { min(a.closed, b.closed) }
    func sharedYears() -> Int { max(0, commonEnd() - commonStart()) }
    func gap() -> Int { max(0, commonStart() - commonEnd()) }
    func name() -> String { "\(a.name) & \(b.name)" }

    func overlapText() -> String {
        if sharedYears() > 0 {
            return "Their original uses overlapped for \(years(sharedYears())) from \(commonStart()) to \(commonEnd())."
        }
        if gap() == 0 { return "One site opened in the year the other closed." }
        return "There were \(years(gap())) between one closing and the other opening."
    }
    func years(_ value: Int) -> String { value == 1 ? "1 year" : "\(value) years" }
    func firstOpened() -> LotSite { a.opened <= b.opened ? a : b }
    func longest() -> LotSite { a.span() > b.span() ? a : b }
    func durationText() -> String {
        let difference = abs(a.span() - b.span())
        if difference == 0 { return "Both operated for \(years(a.span()))." }
        return "\(longest().name) operated for \(years(difference)) longer."
    }
    func openingText() -> String {
        let difference = abs(a.opened - b.opened)
        if difference == 0 { return "Both opened in \(a.opened)." }
        return "\(firstOpened().name) opened \(years(difference)) earlier."
    }
    func sharedEvents() -> [Int] {
        let first = Set(a.events.map(\.year))
        let second = Set(b.events.map(\.year))
        return first.intersection(second).sorted()
    }
    func event(_ year: Int, for site: LotSite) -> String {
        site.events.filter { $0.year == year }.map(\.title).joined(separator: " · ")
    }
    func sharedHistory(_ year: Int) -> String {
        "\(year)\n\(a.name) · \(event(year, for: a))\n\(b.name) · \(event(year, for: b))"
    }
    func nearest(_ site: LotSite, to year: Int) -> LotPhoto? {
        site.photos.min { abs($0.year - year) < abs($1.year - year) }
    }
    func summary(_ site: LotSite, at year: Int, in index: YearIndex) -> String {
        "\(site.name) · \(site.place())\n\(site.lifespan()) · \(years(site.span()))\n\(year) · \(index.phase(site, year).rawValue)"
    }
    func export(_ index: YearIndex, year: Int) -> String {
        let facts = [summary(a, at: year, in: index), summary(b, at: year, in: index),
                     openingText(), durationText(), overlapText()]
        let references = Array(Set(a.sources + b.sources)).sorted()
        return (facts + sharedEvents().map(sharedHistory) + references).joined(separator: "\n\n")
    }
}

struct SiteStudy: View {
    @Environment(\.dismiss) private var dismiss
    let index: YearIndex
    @State private var date: Int
    @State private var left: LotSite
    @State private var right: LotSite
    init(index: YearIndex, year: Int) {
        self.index = index
        _date = State(initialValue: year)
        _left = State(initialValue: index.sites[0])
        _right = State(initialValue: index.sites[1])
    }
    var body: some View {
        let pair = PairAnalysis(a: left, b: right)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Datum.inset) {
                    columns(pair)
                    slider()
                    findings(pair)
                    sharedDates(pair)
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Two histories")
                .toolbar { actions(pair) }
        }.tint(Ink.orange)
    }

    @ToolbarContentBuilder private func actions(_ pair: PairAnalysis) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Done", action: close) }
        ToolbarItem(placement: .primaryAction) {
            ShareLink(item: pair.export(index, year: date), subject: Text(pair.name()))
        }
    }

    private func columns(_ pair: PairAnalysis) -> some View {
        HStack(alignment: .top, spacing: Datum.gutter) {
            column(left, pair, leading: true)
            column(right, pair, leading: false)
        }
    }

    private func column(_ site: LotSite, _ pair: PairAnalysis, leading: Bool) -> some View {
        VStack(alignment: .leading, spacing: Gap.s11) {
            chooser(site, leading: leading)
            preview(pair.nearest(site, to: date))
            VStack(alignment: .leading, spacing: Gap.s7) {
                Text(site.place()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                Text(site.lifespan()).font(ArchiveType.numericHeading).lineLimit(1).minimumScaleFactor(0.75)
                Text(pair.years(site.span())).font(ArchiveType.secondary)
                indicator(site)
            }.padding(.horizontal, Datum.gutter).padding(.bottom, Gap.s14)
        }.plate()
    }
    private func chooser(_ site: LotSite, leading: Bool) -> some View {
        Menu {
            ForEach(index.sites) { item in
                Button { choose(item, leading: leading) } label: {
                    if item.id == site.id { Label(item.name, systemImage: "checkmark") }
                    else { Text(item.name) }
                }
            }
        } label: {
            HStack(spacing: Gap.s5) {
                Text(site.name).lineLimit(3, reservesSpace: true).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(ArchiveType.caption)
            }.font(ArchiveType.emphasis).padding(.horizontal, Datum.gutter).padding(.top, Datum.gutter)
        }
    }
    @ViewBuilder private func preview(_ frame: LotPhoto?) -> some View {
        if let frame {
            LotImage(file: frame.file, pixels: 560).frame(height: 130)
                .overlay(alignment: .bottomLeading) {
                    Text(frame.yearLabel()).font(Datum.label).padding(Gap.s5).background(Ink.shade.opacity(0.8), in: Capsule()).padding(Gap.s8)
                }
        } else { LotSilhouette().frame(height: 130) }
    }
    private func indicator(_ site: LotSite) -> some View {
        let phase = index.phase(site, date)
        return Text(phase.rawValue).compactBadge(tint: phase.color())
    }
    private func slider() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("At the end of \(String(date))").font(Datum.heading)
            Slider(value: Binding(get: { Double(date) }, set: move), in: index.domain(), step: 1)
                .accessibilityLabel("Year").accessibilityValue(String(date))
            Text("Each column shows the photograph closest to that year. Its label gives the actual image date.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }
    private func findings(_ pair: PairAnalysis) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            Text("Original use").eyebrow()
            fact("calendar", pair.openingText())
            fact("square.on.square", pair.overlapText())
            fact("hourglass", pair.durationText())
        }.padding(Gap.s16).plate()
    }
    private func fact(_ icon: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Gap.s13) {
            Image(systemName: icon).foregroundStyle(Ink.orange).frame(width: 20)
            Text(detail).font(ArchiveType.secondary).lineSpacing(Gap.s3)
            Spacer(minLength: 0)
        }
    }
    @ViewBuilder private func sharedDates(_ pair: PairAnalysis) -> some View {
        if !pair.sharedEvents().isEmpty {
            LotSection(title: "Events in the same year")
            ForEach(pair.sharedEvents(), id: \.self) { year in
                Button { date = year } label: {
                    GuideLine(icon: "calendar", title: String(year), detail: "\(pair.event(year, for: left))\n\(pair.event(year, for: right))", symbol: "scope")
                }.buttonStyle(LotPress()).plate()
            }
        }
    }
    private func choose(_ site: LotSite, leading: Bool) {
        if leading {
            if site.id == right.id { right = left }
            left = site
        } else {
            if site.id == left.id { left = right }
            right = site
        }
    }
    private func move(_ target: Double) { date = Int(target.rounded()) }
    private func close() { dismiss() }
}
