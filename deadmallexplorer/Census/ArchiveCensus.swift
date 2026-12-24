import SwiftUI
import UniformTypeIdentifiers

private enum CensusPage: String, CaseIterable {
    case breakdown = "Groups", time = "Periods", audit = "Coverage"
}

struct ArchiveCensus: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(ChronicleLedger.self) private var ledger
    @State private var selection = ResearchSelection.archive
    @State private var page = CensusPage.breakdown
    @State private var dimension = CensusDimension.use
    @State private var metric = CensusMetric.sites
    @State private var ranked = true
    @State private var trend = CensusTrend.active
    @State private var length = 10
    @State private var showEmpty = false
    @State private var gapsOnly = false
    @State private var report: ChronicleTable?
    @State private var exporting = false
    @State private var filename = ""
    @State private var exportError: String?
    @State private var auditPrompt = false

    var body: some View {
        let sites = selection.sites(archive, book)
        let snapshot = CensusSnapshot(sites: sites)
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                ResearchSelectionMenu(selection: $selection)
                if sites.isEmpty { empty() }
                else {
                    summary(snapshot)
                    pages()
                    content(sites)
                }
            }.insets().padding(.vertical, Gap.s14)
        }.lotSurface().navigationTitle("Archive statistics")
            .toolbar { if !sites.isEmpty { actions(snapshot) } }
            .fileExporter(isPresented: $exporting, document: report, contentType: .commaSeparatedText,
                          defaultFilename: filename, onCompletion: finished)
            .alert("Couldn’t save the table", isPresented: showError()) {
                Button("OK") { exportError = nil }
            } message: { Text(exportError ?? "") }
            .confirmationDialog("The coverage table includes personal library activity for the selected sites.",
                                isPresented: $auditPrompt, titleVisibility: .visible) {
                Button("Export coverage CSV") { export(audit(sites).rows(), name: "Coverage") }
            }
    }

    private func summary(_ snapshot: CensusSnapshot) -> some View {
        VStack(spacing: Gap.s14) {
            HStack {
                Text(snapshot.bounds()).font(ArchiveType.numericTitle)
                Spacer()
                Text("\(snapshot.places()) places").eyebrow(tint: Ink.blue)
            }
            HStack {
                ForEach([CensusMetric.sites, .events, .images], id: \.self) { item in
                    metricLabel(item, snapshot.sites)
                }
            }
        }.padding(Gap.s16).plate()
    }

    private func metricLabel(_ item: CensusMetric, _ sites: [LotSite]) -> some View {
        VStack(spacing: Gap.s4) {
            Text(item.formatted(item.value(sites))).foregroundStyle(Ink.orange).font(ArchiveType.numericStat)
            Text(item.rawValue).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }

    private func pages() -> some View {
        Picker("Analysis", selection: $page) {
            ForEach(CensusPage.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented).accessibilityIdentifier("census.pages")
    }

    @ViewBuilder private func content(_ sites: [LotSite]) -> some View {
        switch page {
        case .breakdown: groups(distribution(sites))
        case .time: periods(series(sites))
        case .audit: coverage(audit(sites))
        }
    }

    private func empty() -> some View {
        VStack {
            LotHint(icon: "chart.bar", headline: "No sites in this selection",
                    detail: "Choose a collection with records or switch back to all sites.")
            Button("Use all sites") { selection = .archive }
        }
    }

    private func distribution(_ sites: [LotSite]) -> CensusDistribution {
        CensusDistribution(sites: sites, dimension: dimension, metric: metric)
    }

    private func series(_ sites: [LotSite]) -> CensusSeries {
        CensusSeries(sites: sites, trend: trend, years: length)
    }

    private func audit(_ sites: [LotSite]) -> CensusAudit {
        CensusAudit(sites: sites, links: CensusLinks(book: book, ledger: ledger))
    }

    private func groups(_ values: CensusDistribution) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            groupPickers()
            Text(values.caption()).font(ArchiveType.headline)
            Text(metric.definition()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            ForEach(values.ordered(ranked)) { bar in groupLink(bar, in: values) }
        }
    }

    private func groupPickers() -> some View {
        VStack(spacing: Gap.s10) {
            choice("Group by", $dimension, CensusDimension.allCases)
            Divider()
            choice("Measure", $metric, CensusMetric.allCases)
            Divider()
            Toggle("Largest first", isOn: $ranked)
        }.font(ArchiveType.secondary).padding(Gap.s14).plate()
    }

    private func choice<T: RawRepresentable & Hashable>(_ title: String, _ selected: Binding<T>,
                                                        _ options: [T]) -> some View where T.RawValue == String {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: selected) {
                ForEach(options, id: \.self) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    private func groupLink(_ bar: CensusBar, in values: CensusDistribution) -> some View {
        let drill = CensusDrill.group(bar.group.label, bar.group.sites.map(\.id), values.metric)
        return NavigationLink(value: LotRoute.census(drill)) {
            CensusMeter(title: bar.group.label, detail: bar.label(values.metric),
                        ratio: bar.proportion(values.maximum), tint: Ink.orange)
        }.buttonStyle(LotPress())
    }

    private func periods(_ values: CensusSeries) -> some View {
        LazyVStack(alignment: .leading, spacing: Gap.s14) {
            trendControls()
            Text(values.caption()).font(ArchiveType.headline)
            Text(trend.explanation()).foregroundStyle(Ink.muted).font(ArchiveType.detail)
            Text("Changes compare each period to the previous one, including empty periods.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            ForEach(values.periods) { period in
                if showEmpty || period.count > 0 { periodLink(period, in: values) }
            }
        }
    }

    private func trendControls() -> some View {
        VStack(spacing: Gap.s14) {
            choice("Count", $trend, CensusTrend.allCases)
            Picker("Period length", selection: $length) {
                ForEach([1, 5, 10, 25], id: \.self) { Text($0 == 1 ? "Year" : "\($0) yrs").tag($0) }
            }.pickerStyle(.segmented)
            Toggle("Include empty periods", isOn: $showEmpty)
        }.padding(Gap.s14).plate().font(ArchiveType.secondary)
    }

    private func periodLink(_ period: CensusPeriod, in series: CensusSeries) -> some View {
        let change = period.change(from: series.previous(period))
        let detail = [String(period.count), change].compactMap { $0 }.joined(separator: " · ")
        let drill = CensusDrill.period(period.first, period.length, period.sites.map(\.id), series.trend)
        return NavigationLink(value: LotRoute.census(drill)) {
            CensusMeter(title: period.title(), detail: detail, ratio: Double(period.count) / Double(max(1, series.peak)),
                        tint: Ink.blue, link: period.count > 0)
        }.buttonStyle(LotPress()).disabled(period.count == 0)
    }

    private func coverage(_ values: CensusAudit) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            Toggle("Show only gaps", isOn: $gapsOnly)
            Text("Choose a row to see which sites have this information and which could use more research.")
                .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            if gapsOnly && values.openCount() == 0 {
                LotHint(icon: "checkmark.circle", headline: "Coverage complete", detail: "All selected sites pass these checks.")
            }
            auditSection("Archive records", values.section(personal: false, gapsOnly: gapsOnly))
            auditSection("Your library", values.section(personal: true, gapsOnly: gapsOnly))
        }
    }

    @ViewBuilder private func auditSection(_ title: String, _ items: [CensusCheck]) -> some View {
        if !items.isEmpty {
            Text(title).eyebrow()
            ForEach(items) { check in
                let drill = CensusDrill.coverage(check.field, (check.present + check.missing).map(\.id))
                NavigationLink(value: LotRoute.census(drill)) {
                    CensusMeter(title: check.id, detail: check.percentage(), ratio: check.ratio(), tint: Ink.mint)
                }.buttonStyle(LotPress())
            }
        }
    }

    private func actions(_ snapshot: CensusSnapshot) -> some View {
        Menu {
            ShareLink(item: snapshot.summary(selection.label(archive, book))) {
                Label("Share site summary", systemImage: "square.and.arrow.up")
            }
            Button("Export sites as CSV", systemImage: "tablecells") {
                export(snapshot.siteRows(), name: "Sites")
            }
            Button("Export \(page.rawValue.lowercased()) as CSV", systemImage: "chart.bar.doc.horizontal") {
                exportSection(snapshot.sites)
            }
        } label: { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("Export statistics")
    }

    private func exportSection(_ sites: [LotSite]) {
        switch page {
        case .breakdown: export(distribution(sites).rows(), name: "Groups")
        case .time: export(series(sites).rows(), name: "Periods")
        case .audit: auditPrompt = true
        }
    }

    private func export(_ rows: [[String]], name: String) {
        report = ChronicleTable(rows: rows)
        filename = "Afterlot-\(name)"
        exporting = true
    }

    private func finished(_ outcome: Result<URL, Error>) {
        if case .failure(let error) = outcome, (error as? CocoaError)?.code != .userCancelled {
            exportError = error.localizedDescription
        }
        report = nil
    }

    private func showError() -> Binding<Bool> {
        Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })
    }
}

private struct CensusMeter: View {
    let title: String
    let detail: String
    let ratio: Double
    let tint: Color
    var link = true

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack {
                Text(title).font(ArchiveType.headline)
                Spacer()
                Text(detail).font(ArchiveType.numericDetail).foregroundStyle(tint)
                if link { Image(systemName: "chevron.right").foregroundStyle(Ink.muted).font(ArchiveType.caption) }
            }
            ProgressView(value: ratio).tint(tint).accessibilityHidden(true)
        }.multilineTextAlignment(.leading).padding(Gap.s14).plate()
            .accessibilityElement(children: .combine)
    }
}
