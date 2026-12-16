import SwiftUI

struct LotNotes: View {
    @Environment(LotNotebook.self) private var book
    @Environment(LotCoordinator.self) private var navigator
    let site: LotSite
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                Text(site.name).font(Datum.heading)
                if notes().isEmpty {
                    LotHint(icon: "pencil.and.list.clipboard", headline: "What did you notice?",
                            detail: "Keep observations and questions here. You can attach any site image.")
                }
                ForEach(notes()) { item in MemoCard(note: item, site: site) }
                Button("New note", action: add).buttonStyle(LotPrimaryStyle())
            }.insets().padding(.vertical, 16)
        }.lotSurface().navigationTitle("Site notes")
            .toolbar { if !notes().isEmpty { ShareLink(item: export()) } }
    }
    private func notes() -> [LotMemo] { book.notes(for: site.id) }
    private func add() { navigator.annotate(site) }
    private func export() -> String { notes().map { $0.export(in: archive) }.joined(separator: "\n\n——\n\n") }
    @Environment(LotArchive.self) private var archive
}

struct MemoCard: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @State private var removing = false
    let note: LotMemo
    let site: LotSite
    var showSite = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header()
            if showSite {
                Button(action: open) {
                    Label(site.name, systemImage: "building.2").multilineTextAlignment(.leading).font(.headline)
                }
            }
            Button(action: edit) {
                HStack(alignment: .top, spacing: 13) {
                    if let file = note.photo {
                        LotImage(file: file, pixels: 350).frame(width: 82, height: 85).clipShape(.rect(cornerRadius: 12))
                    }
                    Text(note.text).lineSpacing(3).multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading).lineLimit(6)
                }.contentShape(Rectangle())
            }.buttonStyle(LotPress())
        }.padding(16).plate()
            .confirmationDialog("Delete this note?", isPresented: $removing, titleVisibility: .visible) {
                Button("Delete note", role: .destructive, action: delete)
            }
    }

    private func header() -> some View {
        HStack {
            Text(note.tag).compactBadge()
            Text(note.modified, style: .date).font(.footnote).foregroundStyle(Ink.muted)
            Spacer()
            Menu {
                Button("Edit note", systemImage: "square.and.pencil", action: edit)
                ShareLink(item: note.export(in: archive)) { Label("Share note", systemImage: "square.and.arrow.up") }
                Button("Delete note", systemImage: "trash", role: .destructive, action: confirm)
            } label: { Image(systemName: "ellipsis").frame(width: 32, height: 32) }
                .accessibilityLabel("Note options")
        }
    }
    private func open() { navigator.open(site) }
    private func edit() { navigator.annotate(site, note: note) }
    private func confirm() { removing = true }
    private func delete() { book.removeNote(note.id) }
}

struct MemoEditor: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var draft: LotMemo
    private let site: LotSite
    private let original: LotMemo?
    private let tags = ["Observation", "Question", "Source", "Memory", "Plan"]

    init(site: LotSite, note: LotMemo?, frame: String?) {
        self.site = site
        original = note
        _draft = State(initialValue: note ?? LotMemo(id: UUID(), siteID: site.id, text: "", tag: "Observation", modified: Date(), photo: frame))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(site.name).font(Datum.heading).insets()
                    tagsRow()
                    noteField().insets()
                    if !attachments().isEmpty { photoStrip() }
                }.padding(.vertical, 16)
            }.scrollDismissesKeyboard(.interactively)
                .lotSurface().navigationTitle(original == nil ? "New note" : "Edit note")
                .toolbar { controls() }
        }
    }
    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
        ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!valid()) }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done") { focused = false }
        }
    }

    private func tagsRow() -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack {
                    ForEach(tags, id: \.self) { tag in
                        Button { draft.tag = tag } label: {
                            LotChip(title: tag, selected: tag == draft.tag)
                        }.buttonStyle(LotPress()).id(tag)
                    }
                }.insets()
            }.scrollIndicators(.hidden).onAppear { reader.scrollTo(draft.tag, anchor: .center) }
        }
    }
    private func noteField() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TextEditor(text: $draft.text).scrollContentBackground(.hidden).focused($focused)
                .frame(minHeight: 160).padding(10).plate()
                .accessibilityLabel("Note text")
            Text("\(draft.text.count) / 4000").font(Datum.label).foregroundStyle(draft.text.count > 4000 ? Ink.red : Ink.muted)
        }
    }
    private func photoStrip() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Attached image").eyebrow()
                Spacer()
                if draft.photo != nil { Button("Remove", action: detach).font(.subheadline) }
            }.insets()
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    HStack(spacing: 10) {
                        ForEach(attachments()) { shot in choice(shot) }
                    }.insets()
                }.scrollIndicators(.hidden).onAppear {
                    if let file = draft.photo { proxy.scrollTo(file, anchor: .center) }
                }
            }
        }
    }
    private func choice(_ item: LotPhoto) -> some View {
        Button { toggle(item) } label: {
            LotImage(file: item.file, pixels: 350).frame(width: 105, height: 85)
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { Text(item.yearLabel()).font(Datum.label).padding(9) }
                .clipShape(.rect(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(draft.photo == item.file ? Ink.orange : Ink.clear, lineWidth: 3))
        }.buttonStyle(LotPress()).id(item.file).accessibilityLabel(item.accessibleTitle())
            .accessibilityAddTraits(draft.photo == item.file ? .isSelected : [])
    }

    private func attachments() -> [LotPhoto] { site.withDrawings() }
    private func toggle(_ photo: LotPhoto) { draft.photo = photo.file == draft.photo ? nil : photo.file }
    private func detach() { draft.photo = nil }
    private func valid() -> Bool { !draft.text.trimmed().isEmpty && draft.text.count <= 4000 }
    private func cancel() { dismiss() }
    private func save() {
        guard valid() else { return }
        draft.text = draft.text.trimmed()
        draft.modified = Date()
        book.store(draft)
        dismiss()
    }
}
