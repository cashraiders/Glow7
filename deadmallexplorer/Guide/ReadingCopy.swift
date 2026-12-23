import SwiftUI
import UniformTypeIdentifiers

nonisolated struct ReadingDocument: FileDocument {
    static let readableContentTypes = [UTType.plainText]
    let body: Data

    init(text: String) { body = Data(text.utf8) }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        body = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: body)
    }
}

enum ReadingPart: String, CaseIterable, Identifiable {
    case notes = "Notes", saved = "Bookmarked sites", folders = "Collections", images = "Image references"
    case records = "Personal site histories", timelines = "Timelines"
    var id: String { rawValue }
}

struct ReadingCopy {
    let archive: LotArchive
    let book: LotNotebook
    let ledger: ChronicleLedger

    func count(_ part: ReadingPart) -> Int {
        switch part {
        case .notes: book.notes.count
        case .saved: book.saved.count
        case .folders: book.folders.count
        case .images: book.frames.count
        case .records: archive.personal().count
        case .timelines: ledger.count
        }
    }

    func available() -> [ReadingPart] { ReadingPart.allCases.filter { count($0) > 0 } }
    func itemCount(_ selection: Set<ReadingPart>) -> Int {
        selection.reduce(0) { $0 + count($1) }
    }
    func document(_ selection: Set<ReadingPart>) -> ReadingDocument {
        let sections = available().filter(selection.contains).map(section)
        let intro = "Afterlot\nResearch export · \(Date().formatted(date: .long, time: .omitted))"
        return ReadingDocument(text: ([intro] + sections).joined(separator: "\n\n————————\n\n"))
    }
    private func section(_ part: ReadingPart) -> String {
        let title = part.rawValue.uppercased()
        return ([title] + items(part)).joined(separator: "\n\n")
    }
    private func items(_ part: ReadingPart) -> [String] {
        switch part {
        case .notes: book.notes.map { $0.export(in: archive) }
        case .saved: archive.records(book.saved).map(reference)
        case .folders: book.folders.map(contents)
        case .images: LibraryModel().frames(archive, book).map(imageCredit)
        case .records: archive.personal().map(history)
        case .timelines: ledger.find().map { $0.shareText() }
        }
    }
    private func reference(_ site: LotSite) -> String {
        (["\(site.name) · \(site.place()) · \(site.lifespan())"] + site.sources).joined(separator: "\n")
    }
    private func contents(_ folder: LotFolder) -> String {
        ([folder.name] + archive.records(folder.ids).map(reference)).joined(separator: "\n")
    }
    private func imageCredit(_ item: SavedFrame) -> String {
        [item.site.name, item.photo.fullCredit()].joined(separator: "\n")
    }
    private func history(_ site: LotSite) -> String {
        ([site.outline()] + site.photos.map { $0.fullCredit() }).joined(separator: "\n\n")
    }
}

struct ResearchExport: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(ChronicleLedger.self) private var ledger
    @State private var selected = Set(ReadingPart.allCases)
    @State private var document: ReadingDocument?
    @State private var exporting = false
    @State private var feedback: String?

    private var copy: ReadingCopy { ReadingCopy(archive: archive, book: book, ledger: ledger) }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                if copy.available().isEmpty {
                    LotHint(icon: "doc.plaintext", headline: "No personal entries yet", detail: "Bookmark a site or write a note to include it in a research export.")
                } else {
                    introduction()
                    selection()
                    exportButton()
                    if let feedback { Text(feedback).font(ArchiveType.detail).foregroundStyle(Ink.muted) }
                }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Export research")
            .fileExporter(isPresented: $exporting, document: document, contentType: .plainText,
                          defaultFilename: filename(), onCompletion: finished)
    }

    private func introduction() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Save a reading copy").font(Datum.heading)
            Text("Choose entries to include in a plain text file. It contains citations and photo descriptions. Image files stay on this device.")
                .lineSpacing(Gap.s4).foregroundStyle(Ink.muted)
        }
    }
    private func selection() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            HStack {
                Text("Include").eyebrow()
                Spacer()
                Button(allSelected() ? "Deselect all" : "Select all", action: selectAll)
            }.padding(.bottom, Gap.s9)
            ForEach(copy.available()) { part in row(part) }
        }
    }
    private func row(_ part: ReadingPart) -> some View {
        Button { toggle(part) } label: {
            GuideLine(icon: selected.contains(part) ? "checkmark.circle.fill" : "circle",
                      title: part.rawValue, symbol: "")
                .padding(.trailing, Gap.s33).overlay(alignment: .trailing) {
                    Text(String(copy.count(part))).font(Datum.label).foregroundStyle(Ink.muted).padding(.trailing, Gap.s16)
                }
        }.buttonStyle(LotPress()).plate().accessibilityAddTraits(selected.contains(part) ? .isSelected : [])
    }
    private func allSelected() -> Bool { Set(copy.available()).isSubset(of: selected) }
    private func selectAll() { selected = allSelected() ? [] : Set(copy.available()); feedback = nil }
    private func toggle(_ part: ReadingPart) {
        if selected.contains(part) { selected.remove(part) }
        else { selected.insert(part) }
        feedback = nil
    }
    private func exportButton() -> some View {
        let total = copy.itemCount(selected)
        return Button(total == 1 ? "Export 1 entry" : "Export \(total) entries", action: save)
            .buttonStyle(LotPrimaryStyle()).disabled(total == 0)
    }
    private func filename() -> String { "Afterlot-\(Date().ISO8601Format().prefix(10))" }
    private func save() {
        document = copy.document(selected)
        exporting = true
    }
    private func finished(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url): feedback = "Saved \(url.lastPathComponent)."
        case .failure(let error): feedback = error.localizedDescription
        }
        document = nil
    }
}
