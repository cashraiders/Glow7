import SwiftUI
import PhotosUI

@Observable final class EntryIntake {
    let origin: LotSite?
    let initial: EntryProof
    var draft: EntryProof
    var selected: String?
    var processing = false
    var saving = false
    var showIssues = false
    var warning: String?
    private(set) var progress = 0
    private(set) var staged: [String: EntryPrint] = [:]
    private let processor = EntryDarkroom()
    private var importJob: Task<Void, Never>?

    init(_ site: LotSite?) {
        origin = site
        initial = EntryProof(site)
        draft = initial
        selected = initial.negatives.first?.id
    }

    func dirty() -> Bool { draft != initial }
    func busy() -> Bool { processing || saving }
    func available() -> Int { EntryProof.maximum - draft.negatives.count }
    func current() -> Int? { draft.negatives.firstIndex { $0.id == selected } }

    func choose(_ id: String) {
        selected = id
    }

    func remove(_ id: String) {
        guard let index = draft.negatives.firstIndex(where: { $0.id == id }) else { return }
        draft.negatives.remove(at: index)
        staged[id] = nil
        if id == selected {
            selected = draft.negatives.isEmpty ? nil : draft.negatives[min(index, draft.negatives.count - 1)].id
        }
    }

    func move(to position: Int) {
        guard let index = current(), draft.negatives.indices.contains(position) else { return }
        let item = draft.negatives.remove(at: index)
        draft.negatives.insert(item, at: position)
    }

    func undatedCount() -> Int {
        draft.negatives.filter { $0.year.trimmed().isEmpty }.count
    }

    func fillUndated(_ year: Int) {
        for index in draft.negatives.indices where draft.negatives[index].year.trimmed().isEmpty {
            draft.negatives[index].year = String(year)
        }
    }

    func begin(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty, !busy() else { return }
        processing = true
        progress = 0
        importJob = Task { await receive(Array(items.prefix(available()))) }
    }

    private func receive(_ items: [PhotosPickerItem]) async {
        var failures = 0
        var selectedFirst = false
        for item in items {
            do {
                try Task.checkCancellation()
                let result = try await processor.develop(item)
                try Task.checkCancellation()
                staged[result.file] = result
                let year = EntryProof.date(result.captureYear).map(String.init) ?? ""
                draft.negatives.append(EntryNegative(file: result.file, year: year))
                if !selectedFirst || selected == nil {
                    choose(result.file)
                    selectedFirst = true
                }
            } catch {
                if Task.isCancelled { return }
                failures += 1
            }
            progress += 1
        }
        processing = false
        importJob = nil
        if failures > 0 {
            warning = failures == 1
                ? "One photo could not be opened. Check that the original is available in Photos and try again."
                : "\(failures) photos could not be opened. Check that the originals are available in Photos and try again."
        }
    }

    func stop() {
        importJob?.cancel()
        importJob = nil
        processing = false
    }

    func missing(from record: LotSite) -> Set<String> {
        Set(initial.negatives.map(\.id)).subtracting(record.photos.map(\.file))
    }

    func save(to archive: LotArchive, notebook: LotNotebook) async -> LotSite? {
        guard !busy(), let record = draft.record(revising: origin) else { return nil }
        saving = true
        defer { saving = false }
        do {
            let additions = Array(staged.values)
            try await processor.commit(additions)
            guard archive.store(record) else {
                // The original files belong to the previous record. Only remove the
                // freshly generated UUIDs, retaining their in-memory bytes for retry.
                LotMedia.discard(Set(additions.map(\.file)))
                throw CocoaError(.fileWriteUnknown)
            }
            let removed = missing(from: record)
            if !removed.isEmpty { notebook.forgetPhotos(removed) }
            return record
        } catch {
            warning = "The photos could not be saved. Check the available storage on this device and try again."
            return nil
        }
    }
}

struct EntryFilmstrip: View {
    @Bindable var intake: EntryIntake
    @State private var choices: [PhotosPickerItem] = []
    @State private var removePrompt = false

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            title()
            if !intake.draft.negatives.isEmpty {
                strip()
                if let index = intake.current() {
                    captionEditor(index)
                }
            }
            if intake.processing {
                loading()
            } else if intake.available() > 0 {
                picker()
            }
        }
        .onChange(of: choices) { _, selected in intake.begin(selected) }
        .onChange(of: intake.processing) { _, active in if !active { choices = [] } }
        .confirmationDialog("Remove this photo?", isPresented: $removePrompt, titleVisibility: .visible) {
            Button("Remove photo", role: .destructive, action: removeSelected)
            Button("Keep photo", role: .cancel) {}
        } message: {
            Text("Saving will remove this app’s copy and detach it from your notes. Your original stays in Photos.")
        }
    }

    private func title() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Photos").font(Datum.heading)
                Spacer()
                Text("\(intake.draft.negatives.count) / \(EntryProof.maximum)").compactBadge()
            }
            Text(intake.draft.negatives.isEmpty
                ? "Optional. Add two views to compare them."
                 : "The first photo is the cover. Select any view to set its year and caption.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func strip() -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Gap.s10) {
                    ForEach(Array(intake.draft.negatives.enumerated()), id: \.element.id) { index, item in
                        preview(item, index: index).id(item.id)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onChange(of: intake.current()) { _, _ in
                if let id = intake.selected { reader.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func preview(_ item: EntryNegative, index: Int) -> some View {
        let active = intake.selected == item.id
        return Button {
            intake.choose(item.id)
        } label: {
            thumbnail(item.id)
                .frame(width: 105, height: 85)
                .clipShape(.rect(cornerRadius: Corner.r13))
                .overlay(alignment: .topLeading) {
                    if index == 0 { marker("star.fill", Ink.orange) }
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.issue() != nil { marker("exclamationmark.triangle.fill", Ink.sun) }
                }
                .padding(Gap.s3)
                .overlay(RoundedRectangle(cornerRadius: Corner.r16).strokeBorder(active ? Ink.orange : Ink.clear, lineWidth: 2))
        }.buttonStyle(LotPress())
            .accessibilityLabel("Photo \(index + 1)" + (index == 0 ? ", cover" : ""))
            .accessibilityValue(item.issue() ?? "\(item.caption) \(item.year)")
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder private func thumbnail(_ file: String) -> some View {
        if let pending = intake.staged[file] {
            Image(decorative: pending.thumbnail, scale: 1).resizable().scaledToFill()
        } else {
            LotImage(file: file, pixels: 320)
        }
    }

    private func marker(_ icon: String, _ tint: Color) -> some View {
        Image(systemName: icon).font(ArchiveType.smallIcon).foregroundStyle(tint)
            .frame(width: 25, height: 25).background(Ink.shade.opacity(0.8), in: Circle()).padding(Gap.s6)
    }

    private func photoBinding(_ item: EntryNegative) -> Binding<EntryNegative> {
        Binding(get: {
            intake.draft.negatives.first { $0.id == item.id } ?? item
        }, set: { updated in
            if let index = intake.draft.negatives.firstIndex(where: { $0.id == item.id }) {
                intake.draft.negatives[index] = updated
            }
        })
    }

    private func captionEditor(_ index: Int) -> some View {
        let item = photoBinding(intake.draft.negatives[index])
        return VStack(alignment: .leading, spacing: Datum.gutter) {
            HStack(alignment: .center) {
                Text("Photo \(index + 1)").eyebrow(tint: Ink.orange)
                Spacer()
                actions(index)
            }
            EntryText(label: "Photo year", hint: "YYYY", text: item.year, keyboard: .numberPad)
            if let message = item.wrappedValue.issue(), item.wrappedValue.creditIssue() != message {
                EntryWarning(text: message)
            }
            EntryText(label: "Caption", hint: "What changed in this view?", text: item.caption, optional: true, rows: 2)
            EntryCreditFields(item: item)
        }
        .padding(Gap.s14).plate().id("caption-\(item.wrappedValue.id)")
    }

    private func actions(_ index: Int) -> some View {
        Menu {
            if index > 0 {
                Button { intake.move(to: 0) } label: { Label("Make cover", systemImage: "star") }
                if index > 1 {
                    Button { intake.move(to: index - 1) } label: { Label("Move left", systemImage: "arrow.left") }
                }
            }
            if index + 1 < intake.draft.negatives.count {
                Button { intake.move(to: index + 1) } label: { Label("Move right", systemImage: "arrow.right") }
            }
            if let year = EntryProof.date(intake.draft.negatives[index].year), intake.undatedCount() > 0 {
                Button { intake.fillUndated(year) } label: {
                    Label("Use \(String(year)) for undated photos", systemImage: "calendar.badge.plus")
                }
            }
            Button(role: .destructive) { removePrompt = true } label: {
                Label("Remove photo", systemImage: "trash")
            }
        } label: {
            Label("Options", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly).font(ArchiveType.heading).foregroundStyle(Ink.orange)
                .frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
        }.accessibilityLabel("Photo options")
    }

    private func removeSelected() {
        if let id = intake.selected { intake.remove(id) }
    }

    private func picker() -> some View {
        PhotosPicker(selection: $choices, maxSelectionCount: intake.available(),
                     selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current) {
            Label(intake.draft.negatives.isEmpty ? "Add photos" : "Add more photos", systemImage: "photo.badge.plus")
                .font(ArchiveType.headline).foregroundStyle(Ink.orange)
                .frame(maxWidth: .infinity, minHeight: Datum.buttonHeight).plate(Ink.raised.opacity(0.6), radius: Datum.primaryRadius)
        }
        .buttonStyle(LotPress())
    }

    private func loading() -> some View {
        HStack(spacing: Datum.gutter) {
            ProgressView(value: Double(intake.progress), total: Double(max(1, choices.count))) {
                Text("Preparing photos").font(ArchiveType.detail)
            }
            Button("Stop", action: intake.stop).frame(minHeight: Datum.minimumTarget)
        }
    }
}

private struct EntryCreditFields: View {
    @Binding var item: EntryNegative
    @State private var showCredit: Bool

    init(item: Binding<EntryNegative>) {
        _item = item
        _showCredit = State(initialValue: item.wrappedValue.hasCredit())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            DisclosureGroup(isExpanded: $showCredit) {
                VStack(alignment: .leading, spacing: Datum.gutter) {
                    EntryText(label: "Credit", hint: "Photographer or collection", text: $item.credit, optional: true)
                    EntryText(label: "Photo source", hint: "https://", text: $item.reference, optional: true, keyboard: .URL)
                }
            } label: {
                Label("Photo credit", systemImage: "person.text.rectangle")
                    .font(ArchiveType.control)
                    .frame(minHeight: Datum.minimumTarget)
            }
            if let issue = item.creditIssue() { EntryWarning(text: issue) }
        }
    }
}
