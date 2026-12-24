import SwiftUI

struct FolderCover: View {
    @Environment(LotArchive.self) private var archive
    let folder: LotFolder
    var body: some View {
        HStack(spacing: Gap.s16) {
            cover()
            VStack(alignment: .leading, spacing: Gap.s7) {
                Text(folder.name).font(ArchiveType.headline)
                Label(siteCount(), systemImage: folder.symbol).font(ArchiveType.secondary).foregroundStyle(Ink.orange)
            }
            Spacer()
            Image(systemName: "chevron.right").font(ArchiveType.captionBold).foregroundStyle(Ink.muted)
        }.padding(Datum.gutter).plate().multilineTextAlignment(.leading)
    }
    @ViewBuilder private func cover() -> some View {
        if let shot = folder.ids.lazy.compactMap(archive.site).first?.cover() {
            LotImage(file: shot.file, pixels: 350).frame(width: 84, height: 74).clipShape(.rect(cornerRadius: Corner.r12))
        } else {
            Image(systemName: folder.symbol).font(ArchiveType.heading).foregroundStyle(Ink.orange).frame(width: 84, height: 74).plate(Ink.raised)
        }
    }
    private func siteCount() -> String { folder.ids.count == 1 ? "1 site" : "\(folder.ids.count) sites" }
}

struct FolderPicker: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false
    let site: LotSite

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Gap.s14) {
                    Text(site.name).font(Datum.heading)
                    Button(action: create) { GuideLine(icon: "folder.badge.plus", title: "New collection") }.plate()
                    ForEach(book.folders) { folder in choice(folder) }
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Collections")
                .toolbar { Button("Done", action: close) }
                .sheet(isPresented: $creating) { FolderEditor(folder: nil, adding: site.id) }
        }.presentationDetents([.medium, .large])
    }

    private func choice(_ value: LotFolder) -> some View {
        let included = value.includes(site.id)
        return Button { book.toggleEntry(site.id, folderID: value.id) } label: {
            GuideLine(icon: value.symbol, title: value.name, symbol: included ? "checkmark.circle.fill" : "circle")
        }.plate().accessibilityValue(included ? "Included" : "Not included")
    }
    private func create() { creating = true }
    private func close() { dismiss() }
}

struct FolderEditor: View {
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @State private var draft: LotFolder
    @State private var saveFailed = false
    private let new: Bool
    private let fromSite: Bool
    private let symbols = ["folder", "building.2", "film", "bag", "calendar", "map", "bookmark", "clock", "star", "tram"]

    init(folder: LotFolder?, adding: String?, suggestedIDs: [String] = []) {
        _draft = State(initialValue: folder ?? LotFolder(id: UUID(), name: "", symbol: "folder", ids: adding.map { [$0] } ?? suggestedIDs))
        new = folder == nil
        fromSite = adding != nil
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s19) {
                    nameField()
                    iconPicker()
                    membership()
                }.insets().padding(.vertical, Gap.s14)
            }.scrollDismissesKeyboard(.immediately).lotSurface()
                .navigationTitle(new ? "New collection" : "Edit collection")
                .toolbar { actions() }
                .safeAreaInset(edge: .top) {
                    if saveFailed {
                        Text("Your collection could not be saved. Check device storage and try again.")
                            .font(ArchiveType.detail).foregroundStyle(Ink.red).padding().plate()
                    }
                }
        }.tint(Ink.orange)
    }

    private func nameField() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("Collection name").eyebrow()
            TextField("Name this collection", text: $draft.name).padding(Gap.s15).plate(radius: Corner.r13)
            if !draft.name.trimmed().isEmpty && !valid() {
                Text(draft.name.count > 65 ? "Use up to 65 characters." : "That name is already in use.")
                    .foregroundStyle(Ink.red).font(ArchiveType.detail)
            }
        }
    }
    private func iconPicker() -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
            ForEach(symbols, id: \.self) { symbol in
                Button { draft.symbol = symbol } label: {
                    Image(systemName: symbol).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                        .foregroundStyle(draft.symbol == symbol ? Ink.night : Ink.text)
                        .background(draft.symbol == symbol ? Ink.orange : Ink.panel, in: Circle())
                }.accessibilityAddTraits(draft.symbol == symbol ? .isSelected : [])
            }
        }
    }
    private func membership() -> some View {
        let selected = Set(draft.ids)
        return LazyVStack(spacing: Gap.s9) {
            LotSection(title: "Sites", count: draft.ids.count)
            ForEach(archive.sites) { item in
                let included = selected.contains(item.id)
                Button { toggle(item.id) } label: {
                    GuideLine(icon: item.kind.symbol(), title: item.name, detail: item.place(),
                              symbol: included ? "checkmark.circle.fill" : "circle")
                }.plate().accessibilityValue(included ? "Included" : "Not included")
            }
        }
    }
    private func toggle(_ id: String) {
        if draft.includes(id) { draft.ids.removeAll { $0 == id } }
        else { draft.ids.append(id) }
    }
    @ToolbarContentBuilder private func actions() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
        ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!valid()) }
    }
    private func valid() -> Bool { draft.name.count <= 65 && book.uniqueName(draft.name, excluding: draft.id) }
    private func save() {
        guard valid() else { return }
        draft.name = draft.name.trimmed()
        guard book.storeFolder(draft) else { saveFailed = true; return }
        close()
        if new && !fromSite { navigator.showLibrary(.albums) }
    }
    private func close() { dismiss() }
}

struct LotCollection: View {
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    let id: UUID
    var body: some View {
        if let folder = book.folder(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s16) {
                    Button { navigator.editFolder(folder) } label: {
                        FolderCover(folder: folder)
                    }.buttonStyle(LotPress()).accessibilityHint("Edit collection")
                    if folder.ids.isEmpty {
                        Button("Choose sites") { navigator.editFolder(folder) }.buttonStyle(LotPrimaryStyle())
                    } else { SiteShelf(sites: archive.records(folder.ids)) }
                }.insets().padding(.vertical, Gap.s14)
            }.lotSurface().navigationTitle("Collection")
                .toolbar { options(folder) }
                .confirmationDialog("Delete collection? Its sites and notes will stay in the archive.",
                                    isPresented: $confirming, titleVisibility: .visible) {
                    Button("Delete collection", role: .destructive, action: delete)
                }
        }
    }
    private func options(_ folder: LotFolder) -> some View {
        Menu {
            Button("Edit collection", systemImage: "pencil") { navigator.editFolder(folder) }
            if !folder.ids.isEmpty {
                ShareLink(item: export(folder)) { Label("Share reading list", systemImage: "square.and.arrow.up") }
            }
            Button("Delete collection", systemImage: "trash", role: .destructive, action: confirm)
        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Collection options")
    }
    private func export(_ folder: LotFolder) -> String {
        let entries = archive.records(folder.ids).map { "\($0.name) · \($0.place()) · \($0.lifespan())" }
        return ([folder.name] + entries).joined(separator: "\n\n")
    }
    private func confirm() { confirming = true }
    private func delete() { if book.removeFolder(id) { dismiss() } }
}
