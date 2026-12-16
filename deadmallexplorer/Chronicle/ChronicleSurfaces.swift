import SwiftUI

struct ChronicleInput: View {
    let title: String
    let hint: String
    @Binding var text: String
    let limit: Int
    var rows = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).eyebrow()
                Spacer()
                if showCounter() {
                    Text("\(text.count) / \(limit)").font(Datum.label)
                        .foregroundStyle(text.count > limit ? Ink.red : Ink.muted)
                        .accessibilityLabel("\(text.count) of \(limit) characters")
                }
            }
            TextField(hint, text: $text, axis: .vertical)
                .lineLimit(rows...max(rows, rows == 1 ? 3 : 8))
                .textInputAutocapitalization(.sentences).accessibilityLabel(title)
                .padding(14).plate(radius: 14)
            if text.count > limit {
                Text("Shorten this by \(text.count - limit) characters to save.")
                    .font(.footnote).foregroundStyle(Ink.red)
            }
        }
    }

    private func showCounter() -> Bool {
        rows > 1 || text.count > limit * 3 / 4
    }
}

struct ChronicleEditorFrame<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @State private var discard = false
    @State private var failed = false
    let title: String
    let actionTitle: String
    let valid: Bool
    let changed: Bool
    let save: () throws -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    content()
                    Button(actionTitle, action: submit)
                        .buttonStyle(LotPrimaryStyle()).disabled(!valid)
                }
                .insets().padding(.vertical, 22)
            }
            .scrollDismissesKeyboard(.interactively)
            .lotSurface().navigationTitle(title)
            .toolbar { controls() }
            .confirmationDialog("Discard changes?", isPresented: $discard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .chronicleWriteFailure($failed)
        }
        .interactiveDismissDisabled(changed)
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", action: cancel)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button(actionTitle, action: submit).disabled(!valid)
        }
        ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Done", action: closeKeyboard)
        }
    }

    private func closeKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func cancel() {
        if changed { discard = true } else { dismiss() }
    }

    private func submit() {
        guard valid else { return }
        do {
            try save()
            dismiss()
        } catch { failed = true }
    }
}

extension View {
    func chronicleWriteFailure(_ failed: Binding<Bool>) -> some View {
        alert("Couldn’t save timeline", isPresented: failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("No changes were saved. Try again.")
        }
    }

    func chronicleRemovePrompt(_ book: Binding<ChronicleVolume?>, remove: @escaping (UUID) -> Void) -> some View {
        let presented = Binding(
            get: { book.wrappedValue != nil },
            set: { if !$0 { book.wrappedValue = nil } }
        )
        return alert("Delete timeline?", isPresented: presented, presenting: book.wrappedValue) { volume in
            Button("Delete", role: .destructive) { remove(volume.id) }
            Button("Cancel", role: .cancel) {}
        } message: { volume in
            Text("“\(volume.title)” and its events will be removed from this device. The original site records will stay in place.")
        }
    }
}

struct ChronicleSiteLine: View {
    let site: LotSite
    var action = "chevron.right"

    var body: some View {
        HStack(spacing: 14) {
            thumbnail().frame(width: 62, height: 62)
                .clipShape(.rect(cornerRadius: 12)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(site.name).font(.headline).foregroundStyle(Ink.text)
                Text(metadata()).font(.footnote).foregroundStyle(Ink.muted)
            }
            Spacer(minLength: 0)
            if !action.isEmpty {
                Image(systemName: action).font(.subheadline.bold()).foregroundStyle(Ink.orange)
            }
        }
        .padding(12).plate().contentShape(Rectangle()).multilineTextAlignment(.leading)
    }

    private func metadata() -> String {
        [site.city, ChronicleWords.events(site.events.count)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    @ViewBuilder private func thumbnail() -> some View {
        if let file = site.photos.first?.file {
            LotImage(file: file, pixels: 220)
        } else {
            Ink.raised.overlay { Image(systemName: "building.2.fill").foregroundStyle(Ink.blue) }
        }
    }
}

struct ChronicleSiteMenu: View {
    @Environment(LotArchive.self) private var archive
    let selection: String?
    let choose: (String?) -> Void

    var body: some View {
        Menu {
            option(nil, "No site")
            ForEach(archive.sites) { site in option(site.id, site.name) }
        } label: {
            GuideLine(icon: "building.2", title: selectedName(), symbol: "chevron.up.chevron.down")
                .plate(radius: 14)
        }
        .accessibilityLabel("Site").accessibilityValue(selectedName())
    }

    private func selectedName() -> String {
        guard let selection else { return "No site" }
        return archive.site(selection)?.name ?? "Site removed"
    }

    private func option(_ id: String?, _ name: String) -> some View {
        Button { choose(id) } label: {
            if id == selection { Label(name, systemImage: "checkmark") }
            else { Text(name) }
        }
    }
}

struct ChronicleBookActions: View {
    @Environment(ChronicleLedger.self) private var ledger
    let book: ChronicleVolume
    let desk: ChronicleDesk
    let duplicate: (UUID) -> Void

    var body: some View {
        Button("Edit details", systemImage: "pencil") { desk.sheet = .rename(book) }
        Button(book.pinned ? "Unpin" : "Pin", systemImage: book.pinned ? "pin.slash" : "pin") {
            desk.commit { try ledger.togglePin(book) }
        }
        Button("Duplicate timeline", systemImage: "doc.on.doc", action: duplicateVolume)
        Divider()
        Button("Delete timeline", systemImage: "trash", role: .destructive) {
            desk.deleteVolume = book
        }
    }

    private func duplicateVolume() {
        desk.commit { duplicate(try ledger.duplicate(book)) }
    }
}

struct ChroniclePaper: View {
    let presentation: ChronicleDesk.Sheet
    let desk: ChronicleDesk

    var body: some View {
        switch presentation {
        case .start(let site):
            ChronicleWriter(site: site, completed: desk.finishCreation)
        case .rename(let book):
            ChronicleWriter(editing: book)
        case .write(let book, let entry):
            ChronicleEventEditor(volume: book, entry: entry)
        case .add(let book):
            ChroniclePullSheet(volume: book)
        }
    }
}
