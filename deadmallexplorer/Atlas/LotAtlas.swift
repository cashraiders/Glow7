import SwiftUI

enum AtlasSection: String, CaseIterable, Identifiable {
    case map = "Map", list = "List", areas = "Places", route = "Route"
    var id: String { rawValue }
}

enum AtlasSheet: String, Identifiable {
    case filters, origin, distance, importStops, save, report, addStops
    var id: String { rawValue }
}

@Observable final class AtlasSession {
    let planner = AtlasPlanner()
    var section = AtlasSection.map
    var query = AtlasQuery()
    var units: AtlasUnits = Locale.current.measurementSystem == .us ? .miles : .kilometers
    var coordinates = AtlasCoordinateStyle.decimal
    var selectedID: String?
    var originID: String?
    var sheet: AtlasSheet?
    var grouping = AtlasGrouping.city
    var closeUp = false

    init(initialID: String?) {
        originID = initialID
        selectedID = initialID
    }

    func membership(_ book: LotNotebook) -> AtlasMembership {
        AtlasMembership(saved: book.savedIDs, noted: Set(book.notes.map(\.siteID)), route: Set(planner.current.ids))
    }

    func results(_ index: AtlasIndex, book: LotNotebook) -> [AtlasReading] {
        guard let origin = index.origin(originID) else { return [] }
        return index.results(query, from: origin, membership: membership(book))
    }

    func selection(_ results: [AtlasReading]) -> AtlasReading? {
        results.first { $0.id == selectedID } ?? results.first
    }

    func chooseOrigin(_ pin: AtlasPin) {
        originID = pin.id
        selectedID = pin.id
        closeUp = false
    }

    func locate(_ pin: AtlasPin) {
        selectedID = pin.id
        section = .map
        closeUp = true
    }

    func measure(_ pin: AtlasPin) {
        selectedID = pin.id
        sheet = .distance
    }

    func showGroup(_ group: AtlasGroup) {
        query.focus(group)
        section = .list
    }

    func resetSearch() {
        query = AtlasQuery()
        closeUp = false
    }

    func refresh(_ index: AtlasIndex) {
        planner.reconcile(Set(index.pins.map(\.id)))
        if index.pin(originID) == nil { originID = index.origin(nil)?.id }
        if index.pin(selectedID) == nil { selectedID = nil }
        if let city = query.city, !index.cities(in: nil).contains(city) { query.city = nil }
        if let region = query.region, !index.regions().contains(region) { query.region = nil }
    }
}

struct LotAtlas: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @State private var session: AtlasSession
    @State private var index = AtlasIndex(sites: [])

    init(initialID: String? = nil) {
        _session = State(initialValue: AtlasSession(initialID: initialID))
    }

    var body: some View {
        Group {
            if let origin = index.origin(session.originID) {
                workspace(origin, results: session.results(index, book: book))
                    .sheet(item: Binding(get: { session.sheet }, set: { session.sheet = $0 })) { item in
                        panel(item, origin: origin)
                            .presentationBackground(Ink.night).foregroundStyle(Ink.text).tint(Ink.orange)
                    }
            } else {
                ScrollView {
                    LotHint(icon: "map", headline: "No locations", detail: "Add coordinates to a site to start a map.")
                    missingLocations().insets()
                }
            }
        }
        .navigationTitle("Site atlas").lotSurface()
        .toolbar { options() }
        .environment(session)
        .onChange(of: archive.sites, initial: true) { _, sites in
            index = AtlasIndex(sites: sites)
            session.refresh(index)
        }
    }

    private func workspace(_ origin: AtlasPin, results: [AtlasReading]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s14) {
                sectionPicker()
                if session.section == .route {
                    AtlasRouteEditor(index: index, matches: results)
                } else {
                    AtlasHeader(origin: origin)
                    if session.section == .list { searchField() }
                    if results.isEmpty { emptyResults() }
                    else { content(results, origin: origin) }
                    missingLocations()
                }
            }.insets().padding(.vertical, Gap.s14)
        }.scrollDismissesKeyboard(.immediately)
    }

    private func sectionPicker() -> some View {
        @Bindable var session = session
        return Picker("Browse atlas", selection: $session.section) {
            ForEach(AtlasSection.allCases) { section in
                Text(section.rawValue).tag(section)
            }
        }.pickerStyle(.segmented).accessibilityIdentifier("atlas.section")
    }

    private func searchField() -> some View {
        @Bindable var session = session
        return LotSearch(query: $session.query.text, hint: "Find a site, city or year")
    }

    @ViewBuilder private func content(_ results: [AtlasReading], origin: AtlasPin) -> some View {
        switch session.section {
        case .map:
            if let selection = session.selection(results) {
                AtlasMapBrowser(results: results, selection: selection, origin: origin)
            }
        case .list:
            resultsHeader(results.count)
            ForEach(results) { match in AtlasRecord(reading: match, origin: origin) }
        case .areas:
            AtlasPlaces(matches: results, origin: origin)
        case .route: EmptyView()
        }
    }

    private func resultsHeader(_ count: Int) -> some View {
        @Bindable var session = session
        return HStack {
            LotSection(title: "Sites", count: count)
            Menu {
                Picker("Sort", selection: $session.query.order) {
                    ForEach(AtlasSort.allCases) { order in Label(order.rawValue, systemImage: order.symbol()).tag(order) }
                }
            } label: {
                Label(session.query.order.rawValue, systemImage: "arrow.up.arrow.down")
                    .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    private func emptyResults() -> some View {
        VStack {
            LotHint(icon: "magnifyingglass", headline: "No sites in range",
                    detail: "Change the reference site, expand the radius or remove a filter.")
            Button("Show all sites", action: session.resetSearch).buttonStyle(LotPrimaryStyle())
        }
    }

    @ViewBuilder private func missingLocations() -> some View {
        if !index.missing.isEmpty {
            DisclosureGroup("Without coordinates (\(index.missing.count))") {
                ForEach(index.missing) { AtlasUnplaced(site: $0) }
            }.font(ArchiveType.control).padding(Gap.s14).plate()
        }
    }

    private func options() -> some ToolbarContent {
        @Bindable var session = session
        return ToolbarItem(placement: .primaryAction) {
            Menu {
                Picker("Distance", selection: $session.units) {
                    ForEach(AtlasUnits.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Coordinates", selection: $session.coordinates) {
                    ForEach(AtlasCoordinateStyle.allCases) { Text($0.rawValue).tag($0) }
                }
                Button("All sites", systemImage: "globe.americas") {
                    session.resetSearch()
                    session.section = .list
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Atlas options")
        }
    }

    @ViewBuilder private func panel(_ sheet: AtlasSheet, origin: AtlasPin) -> some View {
        let route = session.planner.current.itinerary(in: index)
        switch sheet {
        case .filters:
            AtlasFilterPanel(index: index, origin: origin, membership: session.membership(book), draft: session.query)
        case .origin:
            AtlasSitePicker(index: index, mode: .origin)
        case .addStops:
            AtlasSitePicker(index: index, mode: .stops)
        case .distance:
            if let target = index.pin(session.selectedID) {
                AtlasDistancePanel(index: index, start: origin, end: target)
            }
        case .importStops:
            AtlasImportPanel(index: index, matches: session.results(index, book: book))
        case .save:
            AtlasSavePanel(route: route, name: route.suggestedName(used: book.folders.map(\.name)))
        case .report:
            AtlasReportPanel(route: route)
        }
    }
}

private struct AtlasUnplaced: View {
    @Environment(LotCoordinator.self) private var navigator
    let site: LotSite

    var body: some View {
        Button {
            if site.owned() { navigator.edit(site) }
            else { navigator.open(site) }
        } label: {
            GuideLine(icon: site.owned() ? "pencil" : "doc.text", title: site.name,
                      detail: site.owned() ? "Edit coordinates" : "View record")
        }
    }
}

private struct AtlasHeader: View {
    @Environment(AtlasSession.self) private var session
    let origin: AtlasPin

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            HStack(spacing: Datum.gutter) {
                originPicker()
                RoundKey(title: "Filter sites", icon: "slider.horizontal.3", active: session.query.activeCount() > 0) {
                    session.sheet = .filters
                }
            }
            if let summary = summary() { summaryRow(summary) }
        }
    }

    private func originPicker() -> some View {
        Button { session.sheet = .origin } label: {
            HStack(spacing: Gap.s9) {
                Image(systemName: "scope").foregroundStyle(Ink.orange)
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text("Distance from").eyebrow()
                    Text(origin.site.name).font(ArchiveType.control)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.up.chevron.down").font(ArchiveType.detailBold)
            }.contentShape(Rectangle()).frame(minHeight: Datum.minimumTarget)
        }.buttonStyle(LotPress()).multilineTextAlignment(.leading)
    }

    private func summary() -> String? {
        var labels = session.query.labels(units: session.units)
        let term = session.query.text.trimmed()
        if !term.isEmpty && session.section != .list { labels.insert("“\(term)”", at: 0) }
        return labels.isEmpty ? nil : labels.joined(separator: " · ")
    }

    private func summaryRow(_ text: String) -> some View {
        HStack {
            Text(text).font(ArchiveType.detail).foregroundStyle(Ink.sun)
            Spacer()
            Button("Clear", action: session.resetSearch)
                .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
        }
    }
}
