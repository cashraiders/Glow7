import SwiftUI

enum TimePhase: String, CaseIterable, Identifiable {
    case operating = "In use", closed = "Closed", future = "Yet to open"
    var id: String { rawValue }

    func color() -> Color {
        switch self {
        case .operating: Ink.mint
        case .closed: Ink.orange
        case .future: Ink.blue
        }
    }
    func includes(_ site: LotSite, in year: Int) -> Bool {
        switch self {
        case .operating: site.opened <= year && site.closed > year
        case .closed: site.closed <= year
        case .future: site.opened > year
        }
    }
    func detail(_ site: LotSite) -> String {
        switch self {
        case .operating: "Opened in \(site.opened)"
        case .closed: "Original use ended in \(site.closed)"
        case .future: "Opens in \(site.opened)"
        }
    }
}

struct LensMoment: Identifiable {
    let site: LotSite
    let event: LotEvent
    let index: Int
    var id: String { "\(site.id)-\(index)" }
}

struct YearIndex {
    let sites: [LotSite]
    private let openingOrder: [LotSite]
    let moments: [Int: [LensMoment]]
    let years: [Int]
    let first: Int
    let latest: Int

    init(sites: [LotSite]) {
        self.sites = sites
        openingOrder = sites.sorted { $0.opened < $1.opened }
        let now = Calendar.current.component(.year, from: Date())
        let items = sites.flatMap { site in
            site.events.enumerated().map { LensMoment(site: site, event: $0.element, index: $0.offset) }
        }
        let grouped = Dictionary(grouping: items, by: { $0.event.year })
        moments = grouped
        years = grouped.keys.sorted()
        first = min(years.first ?? now, sites.map(\.opened).min() ?? now, now - 1)
        latest = max(years.last ?? now, sites.map(\.closed).max() ?? now, now)
    }

    func next(after year: Int) -> Int? { years.first { $0 > year } }
    func prior(to year: Int) -> Int? { years.last { $0 < year } }
    func at(_ year: Int) -> [LensMoment] { moments[year] ?? [] }
    func groups(at year: Int) -> [TimePhase: [LotSite]] {
        Dictionary(grouping: openingOrder) { phase($0, year) }
    }
    func domain() -> ClosedRange<Double> { Double(first)...Double(latest) }
    func decadeStarts() -> [Int] { Array(stride(from: first / 10 * 10, through: latest, by: 10)) }
    func available(_ decade: Int) -> [Int] { years.filter { $0 >= decade && $0 < decade + 10 } }
    func clamped(_ year: Int) -> Int { min(latest, max(first, year)) }
    func lane(_ year: Int) -> CGFloat { CGFloat(clamped(year) - first) / CGFloat(latest - first) }
    func value(_ x: CGFloat, width: CGFloat) -> Int {
        let factor = max(0, min(x / max(width, 1), 1))
        return first + Int((factor * CGFloat(latest - first)).rounded())
    }
    func phase(_ site: LotSite, _ year: Int) -> TimePhase {
        TimePhase.allCases.first { $0.includes(site, in: year) } ?? .future
    }
    func text(_ year: Int, groups: [TimePhase: [LotSite]]) -> String {
        let entries = at(year).map { "\($0.site.name) · \($0.event.title)\n\($0.event.detail)" }
        let sections = TimePhase.allCases.compactMap { phase -> String? in
            let names = (groups[phase] ?? []).map(\.name).joined(separator: ", ")
            return names.isEmpty ? nil : "\(phase.rawValue)\n\(names)"
        }
        return (["Afterlot · \(year)", "Status reflects original use at year end."] + entries + sections).joined(separator: "\n\n")
    }
}

struct TimeLens: View {
    @Environment(LotArchive.self) private var archive
    var body: some View {
        YearBrowser(index: YearIndex(sites: archive.sites))
    }
}

private struct YearBrowser: View {
    let index: YearIndex
    @Environment(LotCoordinator.self) private var navigator
    @State private var year = 1988
    @State private var phase = TimePhase.operating
    @State private var comparing = false
    var body: some View {
        let groups = index.groups(at: year)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s19) {
                clock(index)
                explanation()
                moments(index.at(year))
                breakdown(groups)
                if index.sites.count > 1 { compareButton() }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Explore by year")
            .toolbar { ShareLink(item: index.text(year, groups: groups)) }
            .sheet(isPresented: $comparing) { SiteStudy(index: index, year: year) }
    }

    private func clock(_ index: YearIndex) -> some View {
        VStack(spacing: Gap.s17) {
            yearHeader(index)
            graph(index)
            yearControl(index)
            landmark(index)
        }.padding(Gap.s16).plate()
    }

    private func yearHeader(_ index: YearIndex) -> some View {
        HStack {
            step(index.prior(to: year), title: "Previous event", symbol: "chevron.left")
            Spacer()
            Text(String(year)).font(ArchiveType.clockYear)
                .foregroundStyle(Ink.orange).contentTransition(.numericText())
            Spacer()
            step(index.next(after: year), title: "Next event", symbol: "chevron.right")
        }
    }

    private func step(_ destination: Int?, title: String, symbol: String) -> some View {
        RoundKey(title: title, icon: symbol) {
            if let destination { setYear(destination) }
        }.disabled(destination == nil).opacity(destination == nil ? 0.35 : 1)
    }

    private func graph(_ index: YearIndex) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                SurveyGrid(step: 18).foregroundStyle(Ink.rule.opacity(0.5))
                VStack(alignment: .leading, spacing: Gap.s5) {
                    ForEach(index.sites.prefix(18)) { site in
                        bar(site, index: index, width: geo.size.width)
                    }
                }
                Rectangle().fill(Ink.text).frame(width: 2)
                    .offset(x: index.lane(year) * (geo.size.width - 2))
            }.contentShape(Rectangle()).gesture(scrub(index, width: geo.size.width))
        }.frame(height: CGFloat(min(index.sites.count, 18)) * 10 + 9).accessibilityHidden(true)
    }

    private func bar(_ site: LotSite, index: YearIndex, width: CGFloat) -> some View {
        let start = index.lane(site.opened)
        let end = index.lane(site.closed)
        return Capsule().fill(index.phase(site, year).color())
            .frame(width: max(2, width * (end - start)), height: 5)
            .offset(x: start * width)
    }

    private func scrub(_ index: YearIndex, width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0).onChanged { value in
            setYear(index.value(value.location.x, width: width))
        }
    }

    private func yearControl(_ index: YearIndex) -> some View {
        VStack(spacing: 0) {
            Slider(value: Binding(get: { Double(year) }, set: move), in: index.domain(), step: 1)
                .accessibilityLabel("Year").accessibilityValue(String(year))
            HStack {
                Text(String(index.first))
                Spacer()
                Text(String(index.latest))
            }.font(Datum.label).foregroundStyle(Ink.muted)
        }
    }

    private func landmark(_ index: YearIndex) -> some View {
        Menu {
            ForEach(index.decadeStarts(), id: \.self) { decade in
                let options = index.available(decade)
                if !options.isEmpty {
                    Menu("\(String(decade))s") {
                        ForEach(options, id: \.self) { value in
                            Button(String(value)) { setYear(value) }
                        }
                    }
                }
            }
        } label: { Label("Jump to an event year", systemImage: "calendar").font(ArchiveType.emphasis).foregroundStyle(Ink.orange) }
    }

    private func explanation() -> some View {
        Text("Each bar spans a site’s original use. The line marks the end of \(String(year)). A site may later reopen for a different use.")
            .font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineSpacing(Gap.s3)
    }

    @ViewBuilder private func moments(_ events: [LensMoment]) -> some View {
        if !events.isEmpty {
            LotSection(title: "In \(year)", count: events.count)
            ForEach(events) { item in eventRow(item) }
        }
    }

    private func eventRow(_ moment: LensMoment) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Button { navigator.open(moment.site) } label: {
                Label(moment.site.name, systemImage: moment.site.siteIcon()).font(ArchiveType.control)
            }
            Text(moment.event.title).font(ArchiveType.headline)
            Text(moment.event.detail).lineSpacing(Gap.s3).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            Button { navigator.build(moment.site, event: moment.event) } label: {
                Label("Add to timeline", systemImage: "plus").font(ArchiveType.control)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s16).plate()
    }

    private func breakdown(_ groups: [TimePhase: [LotSite]]) -> some View {
        LazyVStack(spacing: Datum.gutter) {
            HStack(spacing: Gap.s7) {
                ForEach(TimePhase.allCases) { group in
                    category(group, count: groups[group]?.count ?? 0)
                }
            }
            let items = groups[phase] ?? []
            if items.isEmpty { Text("No matching sites this year.").font(ArchiveType.secondary).foregroundStyle(Ink.muted).padding() }
            ForEach(items) { site in record(site) }
        }
    }

    private func category(_ group: TimePhase, count: Int) -> some View {
        Button { phase = group } label: {
            VStack(spacing: Gap.s4) {
                Text(String(count)).font(Datum.heading)
                Text(group.rawValue).font(ArchiveType.annotation).lineLimit(1).minimumScaleFactor(0.7)
            }.frame(maxWidth: .infinity).padding(.vertical, Datum.gutter)
                .foregroundStyle(phase == group ? Ink.night : group.color())
                .plate(phase == group ? group.color() : Ink.panel, radius: Corner.r12)
        }.buttonStyle(LotPress()).accessibilityAddTraits(phase == group ? .isSelected : [])
    }

    private func record(_ site: LotSite) -> some View {
        Button { navigator.open(site) } label: {
            GuideLine(icon: site.siteIcon(), title: site.name, detail: phase.detail(site), tint: phase.color())
        }.plate().buttonStyle(LotPress())
    }
    private func compareButton() -> some View {
        Button(action: study) { Label("Compare two histories", systemImage: "rectangle.split.2x1") }
            .buttonStyle(LotPrimaryStyle())
    }
    private func move(_ value: Double) { year = Int(value.rounded()) }
    private func setYear(_ value: Int) { year = value }
    private func study() { comparing = true }
}
