import SwiftUI

enum CensusDrill: Hashable {
    case group(String, [String], CensusMetric)
    case period(Int, Int, [String], CensusTrend)
    case coverage(CensusCoverage, [String])

    @ViewBuilder func screen() -> some View {
        switch self {
        case let .group(label, ids, metric):
            CensusDetail(label: label, ids: ids, metric: metric)
        case let .period(start, length, ids, trend):
            let period = CensusPeriod(first: start, length: length)
            CensusDetail(label: period.title(), ids: ids, period: period, trend: trend)
        case let .coverage(field, ids):
            CensusCoverageDetail(field: field, ids: ids)
        }
    }
}

struct CensusDetail: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    @State private var order = ShelfOrder.alphabetical
    @State private var makingFolder = false
    let label: String
    let ids: [String]
    var metric: CensusMetric?
    var period: CensusPeriod?
    var trend: CensusTrend?

    var body: some View {
        let sites = order.arrange(archive.records(ids))
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s14) {
                overview(sites)
                siteOrder(sites.count)
                ForEach(sites) { site in
                    VStack(alignment: .leading, spacing: Gap.s8) {
                        SiteTile(site: site, grid: false)
                        evidence(site)
                    }
                }
            }.insets().padding(.vertical, Gap.s14)
        }.lotSurface().navigationTitle(label)
            .toolbar { actions(sites) }
            .sheet(isPresented: $makingFolder) {
                FolderEditor(folder: nil, adding: nil, suggestedIDs: sites.map(\.id))
            }
    }

    @ViewBuilder private func overview(_ sites: [LotSite]) -> some View {
        if let metric {
            let group = CensusGroup(label: label, sites: sites)
            VStack(alignment: .leading, spacing: Gap.s8) {
                Text(group.period()).eyebrow(tint: Ink.blue)
                Text("\(metric.rawValue) · \(metric.formatted(metric.value(sites)))").font(Datum.heading)
                Text(metric.definition()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        } else if let trend {
            Text(trend.rawValue).font(Datum.heading)
            Text(trend.explanation()).foregroundStyle(Ink.muted)
        }
    }

    private func siteOrder(_ count: Int) -> some View {
        HStack {
            LotSection(title: "Sites", count: count)
            Picker("Order", selection: $order) {
                ForEach(ShelfOrder.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    @ViewBuilder private func evidence(_ site: LotSite) -> some View {
        if let metric, metric != .sites {
            Text(contribution(site, to: metric)).font(ArchiveType.detailStrong).foregroundStyle(Ink.blue)
                .padding(.leading, Gap.s8)
        }
        if let trend, let period {
            switch trend {
            case .events: eventLinks(site, in: period)
            case .images: images(site, in: period)
            default: Text(timeSummary(site, trend, period)).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func contribution(_ site: LotSite, to metric: CensusMetric) -> String {
        if metric == .typical || metric == .years { return "\(site.span()) years in use" }
        return "\(metric.rawValue) · \(metric.formatted(metric.value([site])))"
    }

    private func timeSummary(_ site: LotSite, _ trend: CensusTrend, _ period: CensusPeriod) -> String {
        if trend == .opening { return "Opened in \(site.opened)" }
        if trend == .closing { return "Original use ended in \(site.closed)" }
        let start = max(site.opened, period.first)
        let end = min(site.closed, period.first + period.length)
        let count = max(0, end - start)
        return count == 1 ? "In use for 1 year in this period" : "In use for \(count) years in this period"
    }

    private func eventLinks(_ site: LotSite, in period: CensusPeriod) -> some View {
        let events = site.events.filter { period.includes($0.year) }.sorted { $0.year < $1.year }
        return ForEach(Array(events.enumerated()), id: \.offset) { _, event in
            Button { navigator.build(site, event: event) } label: {
                GuideLine(icon: "calendar", title: event.summary(), detail: event.detail, symbol: "plus")
            }.plate().buttonStyle(LotPress()).accessibilityHint("Add to timeline")
        }
    }

    private func images(_ site: LotSite, in period: CensusPeriod) -> some View {
        let shots = site.withDrawings().filter { period.includes($0.year) }.sorted { $0.year < $1.year }
        return ScrollView(.horizontal) {
            LazyHStack(spacing: Gap.s10) {
                ForEach(shots) { shot in
                    FrameTile(site: site, photo: shot, layer: layer(shot, at: site)).frame(width: 170)
                }
            }
        }.scrollIndicators(.hidden)
    }

    private func layer(_ shot: LotPhoto, at site: LotSite) -> LotLayer {
        LotLayer.allCases.first { site.frames($0).contains(shot) } ?? .street
    }

    private func actions(_ sites: [LotSite]) -> some View {
        Menu {
            Button("New collection from sites", systemImage: "folder.badge.plus") { makingFolder = true }
            ShareLink(item: CensusSnapshot(sites: sites).summary(label)) {
                Label("Share site list", systemImage: "square.and.arrow.up")
            }
        } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Group actions").disabled(sites.isEmpty)
    }
}

struct CensusCoverageDetail: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotCoordinator.self) private var navigator
    let field: CensusCoverage
    let ids: [String]
    @State private var missing = true
    @State private var collecting = false

    var body: some View {
        let check = CensusCheck(field, sites: archive.records(ids), links: CensusLinks(book: book, ledger: ledger))
        let visible = ShelfOrder.alphabetical.arrange(missing ? check.missing : check.present)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s14) {
                explanation(check)
                modePicker(check)
                if visible.isEmpty { empty() }
                else {
                    collectButton()
                    ForEach(visible) { site in row(site) }
                }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle(field.rawValue)
            .sheet(isPresented: $collecting) {
                FolderEditor(folder: nil, adding: nil, suggestedIDs: visible.map(\.id))
            }
    }

    private func explanation(_ check: CensusCheck) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("\(check.percentage()) covered").font(Datum.heading)
            ProgressView(value: check.ratio()).tint(Ink.mint)
            Text(field.guide()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }.padding(Gap.s14).plate()
    }

    private func modePicker(_ check: CensusCheck) -> some View {
        Picker("Coverage", selection: $missing) {
            Text("Missing (\(check.missing.count))").tag(true)
            Text("Present (\(check.present.count))").tag(false)
        }.pickerStyle(.segmented)
    }

    private func empty() -> some View {
        LotHint(icon: missing ? "checkmark.circle" : "tray", headline: missing ? "No gaps" : "No records yet",
                detail: missing ? "All selected sites have this information." : "Choose Missing to see where to start.")
    }

    private func collectButton() -> some View {
        Button { collecting = true } label: {
            Label("Collect these sites", systemImage: "folder.badge.plus")
                .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
        }.buttonStyle(LotPress()).plate()
    }

    private func row(_ site: LotSite) -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            SiteTile(site: site, grid: false)
            HStack {
                if missing { nextStep(site) }
                else { inspect(site) }
                Spacer()
                if site.owned() { Button("Edit site") { navigator.edit(site) } }
            }.font(ArchiveType.control).padding(.horizontal, Gap.s9).frame(minHeight: Datum.minimumTarget)
        }
    }

    @ViewBuilder private func nextStep(_ site: LotSite) -> some View {
        switch field {
        case .timeline: Button("Build timeline") { navigator.build(site) }
        case .collected: Button("Add to collection") { navigator.file(site) }
        case .illustrated where !site.allFrames().isEmpty: Button("Browse images") { navigator.openGallery(site) }
        default: Button("Write note") { navigator.annotate(site) }
        }
    }

    @ViewBuilder private func inspect(_ site: LotSite) -> some View {
        switch field {
        case .annotated: Button("Read notes") { navigator.openNotes(site) }
        case .location: Button("Locate in atlas") { navigator.go(.research(.atlas(site.id))) }
        case .sources: Button("Read sources") { navigator.openIndex(site) }
        case .comparison, .original, .later, .illustrated: Button("Browse images") { navigator.openGallery(site) }
        case .timeline: timelineMenu(site)
        case .collected: collectionMenu(site)
        case .sequence: Button("Read history") { navigator.open(site) }
        }
    }

    private func timelineMenu(_ site: LotSite) -> some View {
        let volumes = ledger.find().filter { $0.entries.contains { $0.siteID == site.id } }
        return Menu("Linked timelines") {
            ForEach(volumes) { item in Button(item.title) { navigator.openTimeline(item.id) } }
        }
    }

    private func collectionMenu(_ site: LotSite) -> some View {
        Menu("Collections") {
            ForEach(book.folders.filter { $0.includes(site.id) }) { item in
                Button(item.name) { navigator.openFolder(item) }
            }
        }
    }
}
