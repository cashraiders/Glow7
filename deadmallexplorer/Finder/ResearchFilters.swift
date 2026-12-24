import SwiftUI

struct ResearchFilters: View {
    @Environment(LotArchive.self) private var archive
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ResearchQuery
    @State private var dates: ResearchDates
    let apply: (ResearchQuery) -> Void

    init(query: ResearchQuery, apply: @escaping (ResearchQuery) -> Void) {
        _draft = State(initialValue: query)
        _dates = State(initialValue: ResearchDates(query))
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    matching()
                    sitePicker()
                    dateRange()
                    Button("Reset filters", action: clear).frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                }.insets().padding(.vertical, Gap.s16)
            }.scrollDismissesKeyboard(.immediately).lotSurface().navigationTitle("Search filters")
                .toolbar { controls() }
                .safeAreaInset(edge: .bottom) { EditorKeyboardAction() }
        }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Apply", action: confirm).disabled(dates.issue() != nil) }
    }

    private func matching() -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text("Include").eyebrow()
            Picker("Match", selection: $draft.matchAny) {
                Text("All terms").tag(false)
                Text("Any term").tag(true)
            }.pickerStyle(.segmented)
            Toggle("Bookmarked sites only", isOn: $draft.savedOnly)
            Toggle("Personal records only", isOn: $draft.personalOnly)
            Text("Personal records include your sites and their images, notes, collections and timelines.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s16).plate()
    }

    private func sitePicker() -> some View {
        Menu {
            Picker("Site", selection: $draft.siteID) {
                Text("All sites").tag(nil as String?)
                ForEach(ShelfOrder.alphabetical.arrange(archive.sites)) { site in
                    Text(site.name).tag(Optional(site.id))
                }
            }
        } label: {
            GuideLine(icon: "building.2", title: draft.siteID.flatMap(archive.site)?.name ?? "All sites",
                      symbol: "chevron.up.chevron.down")
        }.plate()
    }

    private func dateRange() -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text("Year range").eyebrow()
            HStack {
                yearField("From", $dates.from)
                yearField("Through", $dates.through)
            }
            if let error = dates.issue() { Text(error).font(ArchiveType.detail).foregroundStyle(Ink.red) }
            Text("Sites and timelines can overlap the range. Notes use the last edit year. Undated records are left out.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s16).plate()
    }

    private func yearField(_ title: String, _ value: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            Text(title).font(ArchiveType.detailStrong)
            TextField("Any", text: value).keyboardType(.numberPad).accessibilityLabel(title)
                .padding(Datum.gutter).plate(Ink.raised, radius: Corner.r9)
        }
    }

    private func clear() {
        draft.resetFilters()
        dates = ResearchDates(draft)
    }

    private func confirm() {
        guard dates.issue() == nil else { return }
        dates.apply(to: &draft)
        apply(draft)
    }
}

struct SearchNameEditor: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @State var draft: SavedResearchQuery
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s14) {
                    Text("Search name").eyebrow()
                    TextField("Search name", text: $draft.name).padding(Gap.s14).plate()
                        .submitLabel(.done).onSubmit(save)
                    if let issue = issue() { Text(issue).font(ArchiveType.detail).foregroundStyle(Ink.red) }
                    if failed { Text("Couldn’t save. Check the available storage.").foregroundStyle(Ink.red) }
                    Text("This saves the terms and filters. Results update when the archive changes.")
                        .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Save search")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(issue() != nil) }
                }
        }.presentationDetents([.medium, .large])
    }

    private func issue() -> String? {
        let name = draft.name.trimmed()
        if name.isEmpty || name.count > 65 { return "Use 1 to 65 characters." }
        if book.searches.contains(where: { $0.id != draft.id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            return "A saved search already has this name."
        }
        return nil
    }

    private func save() {
        guard issue() == nil else { return }
        draft.name = draft.name.trimmed()
        if book.saveSearch(draft) { dismiss() }
        else { failed = true }
    }
}
