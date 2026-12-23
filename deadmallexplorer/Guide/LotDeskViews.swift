import SwiftUI

struct LotDeskScreen: View {
    @Environment(LotDeskStore.self) private var desk
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                header()
                if let snapshot = desk.snapshot {
                    DeskContents(edition: snapshot)
                } else if desk.loading {
                    ProgressView("Opening the local edition…")
                } else {
                    Button("Retry desk") { Task { await desk.refresh() } }.buttonStyle(LotPrimaryStyle())
                }
            }.insets().padding(.vertical, Gap.s18)
        }.lotSurface().navigationTitle("Archive desk")
            .task { if desk.snapshot == nil { await desk.refresh() } }
            .refreshable { await desk.refresh() }
    }

    private func header() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            HStack {
                Label(desk.reachable ? "Up to date" : "Offline edition",
                      systemImage: desk.reachable ? "checkmark.icloud" : "internaldrive")
                    .font(ArchiveType.control)
                Spacer()
                if desk.canSync {
                    Button("Refresh") { Task { await desk.refresh() } }
                        .frame(minHeight: Datum.minimumTarget).disabled(desk.loading)
                }
            }
            if let edition = desk.snapshot {
                Text("Revision \(edition.revision) · \(edition.catalog.count) sites · \(edition.stats.photos) photographs")
                    .font(ArchiveType.numericDetail).foregroundStyle(Ink.muted)
            }
            if desk.loading { ProgressView() }
            if desk.hasUpdate {
                Text("A new edition will open on your next launch.").font(ArchiveType.detail)
            }
            if let message = desk.fault { Text(message).font(ArchiveType.detail).foregroundStyle(Ink.muted) }
            if let warning = desk.localWarning { Text(warning).font(ArchiveType.detail).foregroundStyle(Ink.orange) }
        }
    }
}

private struct DeskContents: View {
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    let edition: DeskSnapshot
    @State private var section = "Routes"
    @State private var query = ""
    @State private var answers: [String: Int] = [:]
    @State private var reportNote = ""
    @State private var reportSite = "central"
    @State private var leftId = "central"
    @State private var rightId = "michigan"
    @State private var tripIds = ["central", "michigan", "packard"]
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.inset) {
            Picker("Desk section", selection: $section) {
                ForEach(["Routes", "Study", "Journal"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            switch section {
            case "Routes":
                itinerary()
                compare()
                routes()
                DisclosureGroup("Regions") { regions() }
                DisclosureGroup("Connections") { graph() }
            case "Study":
                search()
                DisclosureGroup("Building types") { kinds() }
                digest()
                briefing()
                DisclosureGroup("Archive summary") { stats() }
                DisclosureGroup("Safety and access") { alerts() }
                DisclosureGroup("Collections") { collections() }
                DisclosureGroup("Dispatches") { dispatches() }
                DisclosureGroup("Archive timeline") { timeline() }
                DisclosureGroup("Tags") { tags() }
                DisclosureGroup("Field methods") { methods() }
                DisclosureGroup("Glossary") { glossary() }
                DisclosureGroup("Test your knowledge") { quiz() }
                DisclosureGroup("Further reading") { reading() }
                DisclosureGroup("Edition history") { changelog() }
            default:
                watchlist()
                checklist()
                reports()
                DisclosureGroup("Writing prompts") { prompts() }
            }
        }
    }

    @ViewBuilder private func digest() -> some View {
        if let digest = desk.digest {
            VStack(alignment: .leading, spacing: Gap.s10) {
                Text("Daily digest").eyebrow()
                Text(digest.prompt.text).font(ArchiveType.headline)
                Text(digest.method.title + " · " + digest.method.detail).foregroundStyle(Ink.muted)
                Button("Open \(digest.random.name)") { open(digest.random.id) }
                    .buttonStyle(LotPrimaryStyle())
            }.padding(Gap.s16).plate()
        }
    }

    @ViewBuilder private func briefing() -> some View {
        if let briefing = desk.briefing {
            VStack(alignment: .leading, spacing: Gap.s10) {
                Text("Daily briefing").eyebrow()
                Text(briefing.headline).font(ArchiveType.panelTitle)
                if let focus = briefing.focus { Text(focus).font(ArchiveType.control) }
                Text(briefing.prompt).foregroundStyle(Ink.muted)
                if let caution = briefing.caution, !caution.isEmpty {
                    Text(caution).font(ArchiveType.detail).foregroundStyle(Ink.orange)
                }
                Button("Open \(briefing.site.name)") { open(briefing.site.id) }
                    .buttonStyle(LotPrimaryStyle())
            }.padding(Gap.s16).plate()
        }
    }

    @ViewBuilder private func stats() -> some View {
        let stats = edition.stats
        Group {
            VStack(spacing: Datum.gutter) {
                HStack {
                    deskStat("Sites", stats.sites)
                    deskStat("Events", stats.events)
                    deskStat("Photos", stats.photos)
                }
                HStack {
                    deskStat("Notes", stats.dispatches)
                    deskStat("Opened", stats.oldestOpening)
                    deskStat("Closed", stats.latestClosure)
                }
            }.padding(.vertical, Datum.gutter).plate()
        }
    }

    private func deskStat(_ title: String, _ value: Int) -> some View {
        VStack(spacing: Gap.s4) {
            Text(String(value)).font(ArchiveType.numericStat)
            Text(title).eyebrow()
        }.frame(maxWidth: .infinity)
    }

    private func alerts() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Desk alerts", count: edition.alerts.count)
            ForEach(edition.alerts) { item in
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text(item.level).eyebrow(tint: Ink.orange)
                    Text(item.title).font(ArchiveType.headline)
                    Text(item.detail).foregroundStyle(Ink.muted)
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func collections() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Desk collections", count: edition.collections.count)
            ForEach(edition.collections) { item in
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text(item.title).font(ArchiveType.headline)
                    Text(item.summary).foregroundStyle(Ink.muted)
                    ForEach(item.siteIds, id: \.self) { id in
                        Button(archive.site(id)?.name ?? id) { open(id) }.font(ArchiveType.secondary)
                    }
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func routes() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Research routes", count: edition.routes.count)
            ForEach(edition.routes) { route in
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text(route.title).font(ArchiveType.headline)
                    Text(route.summary).foregroundStyle(Ink.muted)
                    ForEach(route.stops, id: \.siteId) { stop in
                        Button(stop.prompt) { open(stop.siteId) }
                            .font(ArchiveType.secondary)
                    }
                    if let trip = try? edition.itinerary(route.siteIds) {
                        Text("\(trip.km, specifier: "%.1f") km between sites")
                            .font(ArchiveType.numericDetail).foregroundStyle(Ink.muted)
                    }
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func dispatches() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Field dispatches", count: edition.dispatches.count)
            ForEach(edition.dispatches) { item in
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text(item.title).font(ArchiveType.headline)
                    Text(item.dek).foregroundStyle(Ink.muted)
                    Text(item.body).font(ArchiveType.secondary)
                    Button("Open site") { open(item.siteId) }.font(ArchiveType.control)
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func timeline() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Archive timeline", count: desk.timeline.count)
            ForEach(desk.timeline.suffix(8)) { event in
                Button { open(event.siteId) } label: {
                    GuideLine(icon: "clock", title: "\(event.year) · \(event.title)", detail: event.siteName)
                }.buttonStyle(LotPress()).plate()
            }
        }
    }

    private func regions() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Regions", count: edition.regions.count)
            ForEach(edition.regions) { region in
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text(region.state).font(ArchiveType.headline)
                    Text(region.cities.joined(separator: " · ")).foregroundStyle(Ink.muted)
                    ForEach(region.sites) { site in
                        Button(site.name) { open(site.id) }.font(ArchiveType.secondary)
                    }
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func kinds() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Kinds", count: edition.kinds.count)
            ForEach(edition.kinds) { group in
                Button {
                    query = group.kind
                    desk.search("", kind: group.kind)
                } label: {
                    GuideLine(icon: "square.grid.2x2", title: group.kind, detail: "\(group.count) sites")
                }.buttonStyle(LotPress()).plate()
            }
        }
    }

    private func tags() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Tags", count: edition.tags.count)
            ForEach(edition.tags) { tag in
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text(tag.label).font(ArchiveType.headline)
                    Text(tag.siteIds.compactMap { archive.site($0)?.name }.joined(separator: " · "))
                        .foregroundStyle(Ink.muted)
                }.padding(Gap.s14).plate()
            }
        }
    }

    private func methods() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Field methods", count: edition.methods.count)
            ForEach(edition.methods) { item in
                GuideLine(icon: "binoculars", title: item.title, detail: item.detail)
                    .padding(.vertical, Gap.s4).plate()
            }
        }
    }

    private func prompts() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Note prompts", count: edition.prompts.count)
            ForEach(edition.prompts) { item in
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(item.tag).eyebrow()
                    Text(item.text)
                }.padding(Gap.s14).plate()
            }
        }
    }

    private func glossary() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Glossary", count: edition.glossary.count)
            ForEach(edition.glossary) { item in
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(item.term).font(ArchiveType.headline)
                    Text(item.meaning).foregroundStyle(Ink.muted)
                }.padding(Gap.s14).plate()
            }
        }
    }

    private func checklist() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Field checklist", count: desk.checklist.count)
            ForEach(desk.checklist) { item in
                Button {
                    desk.toggleCheck(item)
                } label: {
                    GuideLine(icon: (item.done ?? false) ? "checkmark.circle.fill" : "checkmark.circle",
                              title: item.title, detail: item.detail, symbol: "")
                }.buttonStyle(LotPress()).plate()
            }
        }
    }

    private func quiz() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Closing-year quiz", count: min(4, edition.quiz.count))
            ForEach(edition.quiz.prefix(4)) { item in
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text(item.prompt).font(ArchiveType.control)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92))]) {
                        ForEach(item.choices, id: \.self) { year in
                            Button(String(year)) { answers[item.id] = year }
                                .buttonStyle(.bordered)
                                .tint(answers[item.id] == year ? Ink.orange : Ink.muted)
                        }
                    }
                }.padding(Gap.s14).plate()
            }
            Button("Grade answers") {
                desk.grade(answers: answers)
            }.buttonStyle(LotPrimaryStyle()).disabled(answers.count < min(4, edition.quiz.count))
            if let score = desk.quizScore {
                Text("Score \(score.score) / \(score.total)").font(ArchiveType.headline)
            }
        }
    }

    private func search() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Desk search")
            LotSearch(query: $query, hint: "City, site or status", focus: false)
            Button("Search desk") { desk.search(query) }.frame(minHeight: Datum.minimumTarget)
            if desk.searched && desk.searchHits.isEmpty { Text("No matching sites.") }
            ForEach(desk.searchHits) { hit in
                Button { open(hit.id) } label: {
                    GuideLine(icon: "building.columns", title: hit.name, detail: "\(hit.city), \(hit.state)")
                }
            }
        }
    }

    private func compare() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Compare sites")
            sitePicker("Left", selection: $leftId)
            sitePicker("Right", selection: $rightId)
            Button("Compare on desk") { desk.compare(left: leftId, right: rightId) }
                .disabled(leftId == rightId)
                .buttonStyle(LotPrimaryStyle())
            if let comparison = desk.comparison, comparison.left.id == leftId, comparison.right.id == rightId {
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text("\(comparison.left.name) vs \(comparison.right.name)").font(ArchiveType.headline)
                    Text("Closure gap \(comparison.yearGap) years · span delta \(comparison.spanDelta)")
                        .foregroundStyle(Ink.muted)
                    if let km = comparison.km { Text("\(km, specifier: "%.1f") km apart") }
                    ForEach(comparison.notes ?? [], id: \.self) { note in
                        Text(note).font(ArchiveType.secondary)
                    }
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func itinerary() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Research route", count: tripIds.count)
            Text("Start at the first site. Each step picks the nearest remaining site. Distances are straight lines, not travel directions.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Menu {
                ForEach(edition.routes) { route in
                    Button(route.title) { tripIds = route.siteIds }
                }
            } label: {
                Label("Choose a route", systemImage: "map").frame(minHeight: Datum.minimumTarget)
            }
            DisclosureGroup("Edit stops", isExpanded: $expanded) {
                ForEach(edition.catalog) { site in
                    Button {
                        if tripIds.contains(site.id) { tripIds.removeAll { $0 == site.id } }
                        else { tripIds.append(site.id) }
                    } label: {
                        Label(site.name, systemImage: tripIds.contains(site.id) ? "checkmark.circle.fill" : "circle")
                            .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget, alignment: .leading)
                    }.accessibilityValue(tripIds.contains(site.id) ? "Selected" : "Not selected")
                }
            }
            Text(tripIds.compactMap { edition.card($0)?.name }.joined(separator: " · "))
                .font(ArchiveType.secondary)
            if desk.canSync {
                Text("Only the selected public site codes are sent to check the calculation.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
            Button("Plan route") {
                let ids = tripIds
                Task { await desk.planTrip(siteIds: ids) }
            }.buttonStyle(LotPrimaryStyle()).disabled(tripIds.count < 2)
            if let trip = desk.trip, trip.siteIds.first == tripIds.first, Set(trip.siteIds) == Set(tripIds) {
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text("\(trip.km, specifier: "%.1f") km across \(trip.stops.count) stops").font(ArchiveType.headline)
                    if let message = desk.routeMessage { Text(message).font(ArchiveType.detail).foregroundStyle(Ink.muted) }
                    ForEach(trip.stops, id: \.siteId) { stop in
                        Button { open(stop.siteId) } label: {
                            GuideLine(icon: "map", title: stop.name, detail: stop.prompt, symbol: "")
                        }.buttonStyle(LotPress())
                    }
                }.padding(Gap.s16).plate()
            }
        }
    }

    private func watchlist() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Desk watchlist", count: desk.watchlist.count)
            if desk.watchlist.isEmpty {
                Text("Open a site dossier to save it on the desk.").foregroundStyle(Ink.muted)
            }
            ForEach(desk.watchlist) { item in
                Button { open(item.siteId) } label: {
                    GuideLine(icon: "bookmark", title: item.site?.name ?? item.siteId, detail: item.reason)
                }.buttonStyle(LotPress()).plate()
            }
        }
    }

    private func reports() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Field reports", count: desk.reports.count)
            sitePicker("Site", selection: $reportSite)
            TextField("Record an observation", text: $reportNote, axis: .vertical)
                .textFieldStyle(.roundedBorder)
            Text("\(reportNote.count) / 1000 characters · Stored on this device")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Button("Save local report") {
                guard let site = edition.card(reportSite) else { return }
                let note = reportNote.trimmingCharacters(in: .whitespacesAndNewlines)
                Task {
                    await desk.sendReport(siteId: site.id, status: site.status, note: note)
                    if desk.localWarning == nil { reportNote = "" }
                }
            }.frame(minHeight: Datum.minimumTarget)
                .disabled(reportNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reportNote.count > 1000)
            ForEach(desk.reports.reversed()) { item in
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(edition.card(item.siteId)?.name ?? item.siteId).font(ArchiveType.headline)
                    Text(item.note.isEmpty ? item.status : item.note)
                    Button("Delete report", role: .destructive) { desk.removeReport(item.id) }.frame(minHeight: Datum.minimumTarget)
                }.padding(Gap.s14).plate()
            }
        }
    }

    private func reading() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Reading list", count: edition.reading.count)
            ForEach(edition.reading) { item in
                if let url = URL(string: item.url) {
                    Link(destination: url) {
                        GuideLine(icon: "books.vertical", title: item.title, detail: archive.site(item.siteId)?.name, symbol: "arrow.up.right")
                    }.buttonStyle(LotPress()).plate()
                }
            }
        }
    }

    @ViewBuilder private func graph() -> some View {
        let graph = edition.graph
        Group {
            VStack(alignment: .leading, spacing: Gap.s10) {
                LotSection(title: "Site graph", count: graph.edges.count)
                Text("\(graph.nodes.count) sites linked by region or kind").foregroundStyle(Ink.muted)
                ForEach(graph.edges.prefix(8), id: \.self) { edge in
                    Text("\(edge.from) → \(edge.to) · \(edge.reason)").font(ArchiveType.detail)
                }
            }.padding(Gap.s16).plate()
        }
    }

    private func changelog() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSection(title: "Desk editions", count: edition.changelog.count)
            ForEach(edition.changelog) { item in
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(item.edition).font(ArchiveType.headline)
                    Text(item.date).eyebrow()
                    Text(item.notes).foregroundStyle(Ink.muted)
                }.padding(Gap.s14).plate()
            }
        }
    }

    private func sitePicker(_ title: String, selection: Binding<String>) -> some View {
        Picker(title, selection: selection) {
            ForEach(desk.catalog) { site in
                Text(site.name).tag(site.id)
            }
        }.pickerStyle(.menu)
    }

    private func open(_ id: String) {
        if let site = archive.site(id) { navigator.open(site) }
    }
}

struct DeskBriefingCard: View {
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotArchive.self) private var archive

    var body: some View {
        if let briefing = desk.briefing {
            Button {
                if let site = archive.site(briefing.site.id) { navigator.open(site) }
            } label: {
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text("Desk briefing").eyebrow(tint: Ink.orange)
                    Text(briefing.headline).font(ArchiveType.headline)
                    Text(briefing.focus ?? briefing.prompt).font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineLimit(3)
                }.padding(Gap.s16).frame(maxWidth: .infinity, alignment: .leading).plate()
            }.buttonStyle(LotPress())
        } else if desk.loading {
            Text("Opening the archive desk…").font(ArchiveType.detail).foregroundStyle(Ink.muted)
        } else if desk.fault != nil {
            Text("Archive desk is offline. Bundled sites stay available.").font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }
}

struct DeskFeaturedStrip: View {
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotArchive.self) private var archive

    var body: some View {
        if !desk.featured.isEmpty {
            VStack(alignment: .leading, spacing: Gap.s10) {
                Text("From the desk").eyebrow(tint: Ink.orange).insets()
                ScrollView(.horizontal) {
                    HStack(spacing: Datum.gutter) {
                        ForEach(desk.featured) { item in
                            Button {
                                if let site = archive.site(item.siteId) { navigator.open(site) }
                            } label: {
                                VStack(alignment: .leading, spacing: Gap.s6) {
                                    Text(item.site.name).font(ArchiveType.headline)
                                    Text(item.reason).font(ArchiveType.detail).foregroundStyle(Ink.muted).lineLimit(3)
                                }.padding(Gap.s14).frame(width: 220, alignment: .leading).plate()
                            }.buttonStyle(LotPress())
                        }
                    }.insets()
                }.scrollIndicators(.hidden)
            }
        }
    }
}

struct DeskDigestCard: View {
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotCoordinator.self) private var navigator

    var body: some View {
        if let digest = desk.digest {
            Button { navigator.show(.desk) } label: {
                VStack(alignment: .leading, spacing: Gap.s8) {
                    Text("Desk digest").eyebrow(tint: Ink.orange)
                    Text(digest.prompt.text).font(ArchiveType.headline)
                    Text(digest.method.title).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                }.padding(Gap.s16).frame(maxWidth: .infinity, alignment: .leading).plate()
            }.buttonStyle(LotPress())
        }
    }
}

struct DeskTimelineStrip: View {
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotArchive.self) private var archive

    var body: some View {
        if !desk.timeline.isEmpty {
            VStack(alignment: .leading, spacing: Gap.s10) {
                Text("Archive years from the desk").eyebrow(tint: Ink.orange)
                ForEach(desk.timeline.suffix(4)) { event in
                    Button {
                        if let site = archive.site(event.siteId) { navigator.open(site) }
                    } label: {
                        GuideLine(icon: "clock", title: "\(event.year) · \(event.title)", detail: event.siteName)
                    }.buttonStyle(LotPress()).plate()
                }
            }
        }
    }
}
