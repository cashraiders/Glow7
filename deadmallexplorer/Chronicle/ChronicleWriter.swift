import SwiftUI

struct ChronicleSeedSheet: View {
    @Environment(LotCoordinator.self) private var navigation
    let site: LotSite
    let event: LotEvent?

    var body: some View {
        ChronicleWriter(site: site, event: event, fromRecord: true, completed: navigation.openTimeline)
    }
}

struct ChronicleWriter: View {
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @State private var title: String
    @State private var summary: String
    @State private var siteID: String?
    @State private var destinationID: UUID?
    @State private var chosen: Set<LotEvent>
    private let initialSite: LotSite?
    private let editing: ChronicleVolume?
    private let seed: LotEvent?
    private let fromRecord: Bool
    private let completed: ((UUID) -> Void)?

    init(
        site: LotSite? = nil, event: LotEvent? = nil, fromRecord: Bool = false,
        editing: ChronicleVolume? = nil, completed: ((UUID) -> Void)? = nil
    ) {
        self.initialSite = site
        self.seed = event
        self.fromRecord = fromRecord
        self.editing = editing
        self.completed = completed
        _title = State(initialValue: editing?.title ?? site?.name ?? "")
        _summary = State(initialValue: editing?.description ?? "")
        _siteID = State(initialValue: site?.id)
        _chosen = State(initialValue: Set(event.map { [$0] } ?? site?.events ?? []))
    }

    var body: some View {
        ChronicleEditorFrame(
            title: heading(), actionTitle: verb(),
            valid: valid(), changed: dirty(), save: save
        ) {
            if fromRecord && ledger.count > 0 { destinationPicker() }
            if destinationID == nil { fields() }
            if editing == nil { eventSource() }
        }
    }

    private func heading() -> String {
        if editing != nil { return "Edit timeline" }
        return fromRecord && ledger.count > 0 ? "Save to timeline" : "New timeline"
    }

    private func verb() -> String {
        if editing != nil { return "Save" }
        return destinationID == nil ? "Create" : "Add"
    }

    private func destination() -> ChronicleVolume? {
        destinationID.flatMap(ledger.volume)
    }

    private func currentSite() -> LotSite? {
        guard let siteID else { return nil }
        return archive.site(siteID) ?? initialSite
    }

    private func options(at site: LotSite) -> [LotEvent] {
        seed.map { [$0] } ?? site.events
    }

    private func selected(at site: LotSite) -> [LotEvent] {
        let options = options(at: site).filter(chosen.contains)
        return destination()?.missing(options, at: site) ?? options
    }

    private func valid() -> Bool {
        if let site = currentSite(), !options(at: site).isEmpty, selected(at: site).isEmpty {
            return false
        }
        if destinationID != nil { return destination() != nil && !chosen.isEmpty }
        return ChronicleWords.valid(title, limit: ChronicleWords.nameLimit) && summary.count <= ChronicleWords.summaryLimit
    }

    private func dirty() -> Bool {
        title != (editing?.title ?? initialSite?.name ?? "") || summary != (editing?.description ?? "")
    }

    private func save() throws {
        if let editing {
            try ledger.revise(editing, title: title, summary: summary)
            return
        }
        let site = currentSite()
        if let book = destination(), let site {
            try ledger.add(selected(at: site), at: site, to: book)
            completed?(book.id)
            return
        }
        let entries = site.map { place in
            selected(at: place).map { ChronicleEntry.imported($0, from: place) }
        } ?? []
        let id = try ledger.create(title, summary: summary, events: entries)
        completed?(id)
    }

    private func changeSite(_ id: String?) {
        let autofill = title.trimmed().isEmpty || title == currentSite()?.name
        siteID = id
        let next = id.flatMap(archive.site)
        if autofill { title = next?.name ?? "" }
        chosen = Set(next?.events ?? [])
    }

    private func chooseDestination(_ id: UUID?) {
        destinationID = id
        guard let site = currentSite() else { return }
        let all = options(at: site)
        chosen = Set(id.flatMap(ledger.volume)?.missing(all, at: site) ?? all)
    }

    @ViewBuilder private func fields() -> some View {
        ChronicleInput(title: "Timeline name", hint: "Name the place or project", text: $title, limit: ChronicleWords.nameLimit)
        ChronicleInput(title: "Description · optional", hint: "What changed here?", text: $summary, limit: ChronicleWords.summaryLimit, rows: 2)
    }

    private func destinationPicker() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Save to").eyebrow()
            Menu {
                Button { chooseDestination(nil) } label: { Label("New timeline", systemImage: "plus") }
                Divider()
                ForEach(ledger.find()) { book in
                    Button { chooseDestination(book.id) } label: {
                        Text(book.title)
                        Text("\(book.span()) · \(book.countLabel())")
                        if book.id == destinationID { Image(systemName: "checkmark") }
                    }
                }
            } label: {
                GuideLine(icon: destinationID == nil ? "plus" : "calendar",
                          title: destination()?.title ?? "New timeline",
                          symbol: "chevron.up.chevron.down").plate(radius: Corner.r14)
            }
        }
    }

    @ViewBuilder private func eventSource() -> some View {
        if !fromRecord && !archive.sites.isEmpty {
            VStack(alignment: .leading, spacing: Gap.s9) {
                Text("Copy site events · optional").eyebrow()
                ChronicleSiteMenu(selection: siteID, choose: changeSite)
                if siteID == nil {
                    Text("Add your own events after creating this timeline.")
                        .font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
            }
        }
        if let site = currentSite() {
            if fromRecord { ChronicleSiteLine(site: site, action: "") }
            if options(at: site).isEmpty {
                Text("This site has no dated records. Add your own events after creating a timeline.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            } else {
                ChronicleChecklist(site: site, events: options(at: site), book: destination(), chosen: $chosen)
            }
        }
    }
}

struct ChroniclePullSheet: View {
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @State private var selection: LotSite?
    @State private var query = ""
    @State private var chosen: Set<LotEvent> = []
    let volume: ChronicleVolume

    var body: some View {
        ChronicleEditorFrame(
            title: "Copy site events", actionTitle: "Add",
            valid: !chosen.isEmpty, changed: false, save: add
        ) {
            if let selection { siteSelection(selection) }
            else { siteList() }
        }
    }

    private func add() throws {
        guard let site = selection else { return }
        try ledger.add(site.events.filter(chosen.contains), at: site, to: volume)
    }

    private func options() -> [LotSite] {
        archive.sites.filter { $0.matches(query) && !$0.events.isEmpty }
    }

    private func choose(_ site: LotSite?) {
        selection = site
        chosen = Set(site.map { volume.missing($0.events, at: $0) } ?? [])
    }

    @ViewBuilder private func siteList() -> some View {
        let sites = options()
        LotSearch(query: $query, hint: "Find a site or city")
        if sites.isEmpty {
            LotHint(icon: "magnifyingglass", headline: "No sites found", detail: "Try a different search.")
        }
        ForEach(sites) { site in
            if volume.missing(site.events, at: site).isEmpty {
                ChronicleSiteLine(site: site, action: "checkmark").opacity(0.65)
                    .accessibilityValue("Already copied")
            } else {
                Button { choose(site) } label: { ChronicleSiteLine(site: site) }
                    .buttonStyle(LotPress())
            }
        }
    }

    @ViewBuilder private func siteSelection(_ site: LotSite) -> some View {
        Button { choose(nil) } label: {
            Label("Change site", systemImage: "chevron.left").font(ArchiveType.headline)
        }
        ChronicleSiteLine(site: site, action: "")
        ChronicleChecklist(site: site, events: site.events, book: volume, chosen: $chosen)
    }
}

private struct ChronicleChecklist: View {
    let site: LotSite
    let events: [LotEvent]
    let book: ChronicleVolume?
    @Binding var chosen: Set<LotEvent>

    var body: some View {
        let available = book?.missing(events, at: site) ?? events
        VStack(alignment: .leading, spacing: Gap.s10) {
            if available.isEmpty {
                Label("Already in this timeline", systemImage: "checkmark.circle.fill")
                    .font(ArchiveType.control).foregroundStyle(Ink.mint)
            } else {
                selectionControls(available)
                if available.count != events.count {
                    Text("Events already copied are hidden.").font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
                ForEach(available.indices, id: \.self) { row(available[$0]) }
            }
        }
    }

    private func selectionControls(_ available: [LotEvent]) -> some View {
        let all = chosen.isSuperset(of: available)
        return HStack {
            Text("\(ChronicleWords.events(chosen.count)) selected").eyebrow()
            Spacer()
            if available.count > 1 {
                Button(all ? "Clear" : "Select all") { chosen = all ? [] : Set(available) }
                    .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    private func row(_ event: LotEvent) -> some View {
        let included = chosen.contains(event)
        return Button { toggle(event) } label: {
            HStack(alignment: .top, spacing: Datum.gutter) {
                Image(systemName: included ? "checkmark.circle.fill" : "circle")
                    .font(ArchiveType.section).foregroundStyle(included ? Ink.orange : Ink.muted)
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(String(event.year)).eyebrow(tint: Ink.orange)
                    Text(event.title).font(ArchiveType.headline).foregroundStyle(Ink.text)
                    if site.chronicleImage(for: event.year) != nil {
                        Label("Includes a dated image", systemImage: "photo")
                            .font(ArchiveType.detail).foregroundStyle(Ink.mint)
                    }
                    if !event.detail.isEmpty {
                        Text(event.detail).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Gap.s14).plate().contentShape(Rectangle()).multilineTextAlignment(.leading)
        }
        .buttonStyle(LotPress()).accessibilityAddTraits(included ? .isSelected : [])
    }

    private func toggle(_ event: LotEvent) {
        if chosen.contains(event) { chosen.remove(event) }
        else { chosen.insert(event) }
    }
}
