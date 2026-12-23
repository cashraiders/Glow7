import SwiftUI

struct ChronicleEventEditor: View {
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @State private var draft: ChronicleEntryDraft
    @State private var confirmRestore = false
    private let volume: ChronicleVolume
    private let entry: ChronicleEntry?
    private let initial: ChronicleEntryDraft

    init(volume: ChronicleVolume, entry: ChronicleEntry?) {
        self.volume = volume
        self.entry = entry
        let sites = Set(volume.entries.compactMap(\.siteID))
        let initial = ChronicleEntryDraft(entry, site: sites.count == 1 ? sites.first : nil)
        self.initial = initial
        _draft = State(initialValue: initial)
    }

    var body: some View {
        ChronicleEditorFrame(
            title: entry == nil ? "New event" : "Edit event",
            actionTitle: entry == nil ? "Add" : "Save",
            valid: draft.valid(), changed: draft != initial, save: save
        ) {
            if let original = entry?.citation { origin(original) }
            else { typePicker() }
            yearField()
            titleAndNote()
            linkedSite()
            if let site = currentSite() { photos(site) }
            if let photo = draft.photograph { selected(photo) }
        }
        .onAppear(perform: detachMissingSite)
    }

    private func currentSite() -> LotSite? {
        draft.siteID.flatMap(archive.site)
    }

    private func detachMissingSite() {
        if entry == nil && currentSite() == nil { draft.chooseSite(nil) }
    }

    private func save() throws {
        if let result = draft.resolve(entry, in: archive) {
            try ledger.write(result, in: volume)
        }
    }

    private func origin(_ source: ChronicleCitation) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Label("Copied from \(entry?.siteName ?? "site record")", systemImage: "doc.on.doc")
                .font(ArchiveType.control)
            if draft.changed(from: source) {
                Text("Edits apply only to this timeline. The original record stays linked.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
                Button("Restore original text") { confirmRestore = true }
                    .font(ArchiveType.control)
                    .confirmationDialog("Replace the year, title and note?", isPresented: $confirmRestore, titleVisibility: .visible) {
                        Button("Restore") { draft.restore(source) }
                        Button("Cancel", role: .cancel) {}
                    }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s14).plate()
    }

    private func typePicker() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Entry type").eyebrow()
            Picker("Entry type", selection: $draft.proposal) {
                Text("My note").tag(false)
                Text("Proposal").tag(true)
            }.pickerStyle(.segmented)
            if draft.proposal {
                Text("Mark an idea for future use or restoration. Shared copies also label it as a proposal.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func yearField() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Year").eyebrow()
            HStack(spacing: Datum.gutter) {
                TextField("YYYY", text: $draft.year).keyboardType(.numberPad)
                    .font(ArchiveType.eventYear)
                    .accessibilityLabel("Event year")
                if draft.year.isEmpty {
                    Button("This year", action: useCurrentYear)
                        .font(ArchiveType.control)
                } else {
                    Button(action: clearYear) {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Ink.muted)
                    }.accessibilityLabel("Clear year")
                }
            }.padding(Gap.s14).plate(radius: Corner.r14)
            if !draft.year.isEmpty && ChronicleWords.year(draft.year) == nil {
                Text("Enter a year from 1000 to 9999.").font(ArchiveType.detail).foregroundStyle(Ink.red)
            }
        }
    }

    private func useCurrentYear() {
        draft.year = String(Calendar(identifier: .gregorian).component(.year, from: Date()))
    }

    private func clearYear() { draft.year = "" }

    @ViewBuilder private func titleAndNote() -> some View {
        ChronicleInput(title: "Event title", hint: "What happened?", text: $draft.headline, limit: ChronicleWords.nameLimit)
        ChronicleInput(title: "Details · optional", hint: "Describe the change or add a source", text: $draft.note, limit: ChronicleWords.noteLimit, rows: 4)
    }

    @ViewBuilder private func linkedSite() -> some View {
        if entry?.citation == nil && !archive.sites.isEmpty {
            VStack(alignment: .leading, spacing: Gap.s9) {
                Text("Site · optional").eyebrow()
                ChronicleSiteMenu(selection: draft.siteID, choose: selectSite)
                Text("Choose a site to use its photos, plans and overhead views. Changing sites removes the current attachment.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func selectSite(_ id: String?) {
        draft.chooseSite(id)
    }

    @ViewBuilder private func photos(_ site: LotSite) -> some View {
        if !site.allFrames().isEmpty || site.drawing != nil {
            ChronicleAttachmentPicker(site: site, selected: draft.photograph, choose: choosePrint)
            if site.owned() {
                Text("Personal images are linked. Removing the image from its site will also hide it here.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func choosePrint(_ photo: LotPhoto) { draft.toggle(photo) }

    private func selected(_ photo: LotPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            if photo.linkedTo(currentSite()) {
                LotImage(file: photo.file, pixels: 740, fit: true)
                    .frame(height: 182).background(Ink.shade).clipShape(.rect(cornerRadius: Corner.r12))
            } else {
                Label("Image removed from site", systemImage: "photo").font(ArchiveType.detail)
                    .foregroundStyle(Ink.muted)
            }
            Text(photo.chronicleDescription()).font(ArchiveType.detail)
            HStack {
                if draft.year != photo.yearLabel() {
                    Button("Use \(photo.yearLabel())") { draft.year = photo.yearLabel() }
                }
                Spacer()
                Button("Remove image", role: .destructive) { draft.photograph = nil }
            }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }
        .padding(Gap.s14).plate()
    }
}

private struct ChronicleAttachmentPicker: View {
    let site: LotSite
    let selected: LotPhoto?
    let choose: (LotPhoto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text("Attach an image · optional").eyebrow()
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: Datum.gutter) {
                    if let drawing = site.drawing { sample(drawing, label: "Plan") }
                    ForEach(site.layers()) { layer in
                        ForEach(site.frames(layer)) { photo in
                            sample(photo, label: label(layer))
                        }
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func label(_ layer: LotLayer) -> String {
        layer == .street ? "Photo" : layer.rawValue
    }

    private func sample(_ photo: LotPhoto, label: String) -> some View {
        let on = selected?.file == photo.file
        return Button { choose(photo) } label: {
            VStack(alignment: .leading, spacing: Gap.s6) {
                LotImage(file: photo.file, pixels: 300).frame(width: 118, height: 85)
                    .clipShape(.rect(cornerRadius: Corner.r12))
                    .overlay { if on { selectedBorder() } }
                Text("\(label) · \(photo.yearLabel())")
                    .font(Datum.micro).foregroundStyle(on ? Ink.orange : Ink.muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
            }.frame(width: 118)
        }
        .buttonStyle(LotPress()).accessibilityLabel("\(label), \(photo.accessibleTitle())")
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func selectedBorder() -> some View {
        RoundedRectangle(cornerRadius: Corner.r12).strokeBorder(Ink.orange, lineWidth: 3)
            .overlay(alignment: .topTrailing) {
                Image(systemName: "checkmark.circle.fill").font(ArchiveType.heading)
                    .symbolRenderingMode(.palette).foregroundStyle(Ink.night, Ink.orange)
                    .padding(Gap.s8)
            }
    }
}
