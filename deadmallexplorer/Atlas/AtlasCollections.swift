import SwiftUI

struct AtlasSource: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let ids: [String]

    static func folder(_ item: LotFolder) -> Self {
        Self(id: item.id.uuidString, name: item.name, symbol: item.symbol, ids: item.ids)
    }

    static func library(_ book: LotNotebook, matches: [AtlasReading], sites: [AtlasPin]) -> [Self] {
        let options = [
            Self(id: "results", name: "Current results", symbol: "slider.horizontal.3", ids: matches.map(\.id)),
            Self(id: "saved", name: "Bookmarks", symbol: "bookmark", ids: book.saved),
            Self(id: "recent", name: "Recent sites", symbol: "clock", ids: book.recent),
            Self(id: "own", name: "My sites", symbol: "person", ids: sites.filter { $0.site.owned() }.map(\.id)),
            Self(id: "all", name: "All mapped sites", symbol: "map", ids: sites.map(\.id))
        ]
        return options.filter { !$0.ids.isEmpty }
    }

    func additions(in index: AtlasIndex, excluding existing: [String]) -> [AtlasPin] {
        let included = Set(existing)
        return index.ordered(ids).filter { !included.contains($0.id) }
    }

    func detail(available: Int) -> String {
        if available == 0 { return "No new mapped sites" }
        let count = available == 1 ? "1 stop" : "\(available) stops"
        let skipped = ids.count - available
        return skipped > 0 ? "\(count) · \(skipped) skipped" : count
    }
}

struct AtlasImportPanel: View {
    @Environment(AtlasSession.self) private var session
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    let index: AtlasIndex
    let matches: [AtlasReading]
    @State private var replacing = false
    @State private var sourceID: String?
    private var existing: [String] { replacing ? [] : session.planner.current.ids }

    var body: some View {
        let sources = AtlasSource.library(book, matches: matches, sites: index.pins)
        let folders = book.folders.map { AtlasSource.folder($0) }
        let selection = selected(sources + folders)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Datum.gutter) {
                    mode()
                    if !folders.isEmpty { sourceList("Collections", folders) }
                    sourceList("Archive", sources)
                    if let selection { preview(selection) }
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Import stops")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .safeAreaInset(edge: .bottom) {
                    if let selection { confirm(selection) }
                }
        }
    }

    private func selected(_ sources: [AtlasSource]) -> AtlasSource? {
        sources.first { $0.id == sourceID }
    }

    private func mode() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            if !session.planner.current.ids.isEmpty {
                Picker("Import mode", selection: $replacing) {
                    Text("Append").tag(false)
                    Text("Replace route").tag(true)
                }.pickerStyle(.segmented)
            }
            Text("Skips repeated stops and sites without coordinates. A route can have up to \(AtlasPlan.maximum) stops.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    @ViewBuilder private func sourceList(_ heading: String, _ sources: [AtlasSource]) -> some View {
        Text(heading).eyebrow().padding(.top, Gap.s8)
        ForEach(sources) { source in option(source) }
    }

    private func option(_ source: AtlasSource) -> some View {
        let count = source.additions(in: index, excluding: existing).count
        let selected = sourceID == source.id
        return Button { sourceID = source.id } label: {
            GuideLine(icon: source.symbol, title: source.name, detail: source.detail(available: count),
                      symbol: selected ? "checkmark.circle.fill" : "circle")
        }.buttonStyle(LotPress()).plate(selected ? Ink.raised : Ink.panel)
            .disabled(count == 0).opacity(count == 0 ? 0.5 : 1)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private func preview(_ selection: AtlasSource) -> some View {
        let pins = selection.additions(in: index, excluding: existing)
        if !pins.isEmpty {
            Text("Stop order").eyebrow().padding(.top, Gap.s8)
            ForEach(Array(pins.enumerated()), id: \.element.id) { offset, pin in
                Text("\(existing.count + offset + 1). \(pin.site.name)").font(ArchiveType.secondary)
            }
        }
    }

    private func confirm(_ selection: AtlasSource) -> some View {
        let pins = selection.additions(in: index, excluding: existing)
        let over = max(0, existing.count + pins.count - AtlasPlan.maximum)
        return VStack(spacing: Gap.s6) {
            if over > 0 {
                Text("This exceeds the route limit by \(over). Select a smaller group.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.red)
            }
            Button(confirmationTitle(count: pins.count)) { apply(pins) }
                .buttonStyle(LotPrimaryStyle()).disabled(over > 0 || pins.isEmpty)
        }.insets().padding(.vertical, Gap.s10).background(Ink.night)
    }

    private func confirmationTitle(count: Int) -> String {
        let label = count == 1 ? "1 stop" : "\(count) stops"
        return (replacing ? "Replace with " : "Add ") + label
    }

    private func apply(_ pins: [AtlasPin]) {
        guard !pins.isEmpty, pins.count + existing.count <= AtlasPlan.maximum else { return }
        session.planner.edit { plan in
            if replacing { plan = AtlasPlan() }
            plan.append(pins.map(\.id))
        }
        dismiss()
    }
}

struct AtlasSavePanel: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    let route: AtlasItinerary
    @State var name: String
    @State private var folderID = UUID()
    @State private var failed = false
    @State private var saved = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s16) {
                    if saved { success() }
                    else {
                        editor()
                        note()
                        Button("Save collection", action: save).buttonStyle(LotPrimaryStyle())
                            .disabled(validation() != nil || route.stops.isEmpty)
                    }
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Save stops")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(saved ? "Done" : "Cancel") { dismiss() }
                    }
                }
        }
    }

    private func editor() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Collection name").eyebrow()
            TextField("Collection name", text: $name)
                .padding(Gap.s14).plate().submitLabel(.done).onSubmit(save)
            if let message = validation() {
                Text(message).font(ArchiveType.detail).foregroundStyle(Ink.red)
            }
            if failed {
                Text("Unable to save. Check device storage and try again.").font(ArchiveType.detail).foregroundStyle(Ink.red)
            }
        }
    }

    private func note() -> some View {
        Text("\(route.countLabel()) will be saved in order. To reopen, select Import stops in Route. The return leg is a separate option.")
            .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
    }

    private func validation() -> String? {
        if name.trimmed().isEmpty { return "Name your collection." }
        if name.trimmed().count > 65 { return "Use up to 65 characters." }
        return book.uniqueName(name, excluding: folderID) ? nil : "That name is already in use."
    }

    private func save() {
        guard !saved, !route.stops.isEmpty, validation() == nil else { return }
        saved = book.storeFolder(route.folder(name: name, id: folderID))
        failed = !saved
    }

    private func success() -> some View {
        LotHint(icon: "checkmark.circle", headline: "Collection saved",
                detail: "Find \(name.trimmed()) in Library under Collections.")
    }
}
