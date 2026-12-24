import SwiftUI
import UniformTypeIdentifiers

/// A deliberate allowlist for export. In particular, never encode LotSite or a notebook entry.
nonisolated struct ImageCitation: Codable, Equatable {
    let number: Int
    let site: String
    let place: String
    let year: Int
    let medium: String
    let caption: String
    let author: String
    let license: String
    let source: String
    let rights: String
    let file: String?
    let width: Int?
    let height: Int?

    init(_ item: IndexedPhoto, number: Int, includeFile: Bool, header: ImageHeader?) {
        self.number = number
        site = item.site.name
        place = item.site.place()
        year = item.photo.year
        medium = item.medium.rawValue
        caption = item.title()
        author = item.photo.author
        license = item.photo.license
        source = item.photo.sourceLink()?.absoluteString ?? ""
        rights = item.photo.rightsLink()?.absoluteString ?? ""
        file = includeFile ? item.id : nil
        width = header?.width
        height = header?.height
    }

    private func dimensions() -> String? {
        guard let width, let height else { return nil }
        return "\(width) × \(height) px"
    }

    func formatted() -> String {
        let subject = [site, place, medium].filter { !$0.isEmpty }.joined(separator: " · ")
        let credit = [author, license].filter { !$0.isEmpty }.joined(separator: " · ")
        let technical = [file, dimensions()].compactMap { $0 }.joined(separator: " · ")
        return ["[\(number)] \(subject) (\(year))", caption, credit, source, rights, technical]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    func fields(includeFile: Bool, includeSize: Bool) -> [String] {
        var row = [String(number), site, place, String(year), medium, caption, author, license, source, rights]
        if includeFile { row.append(file ?? "") }
        if includeSize { row += [width.map(String.init) ?? "", height.map(String.init) ?? ""] }
        return row
    }
}

nonisolated enum ImageCitationFormat: String, CaseIterable, Identifiable {
    case text = "Text", csv = "CSV", json = "JSON"
    var id: String { rawValue }

    func contentType() -> UTType {
        switch self {
        case .text: .plainText
        case .csv: .commaSeparatedText
        case .json: .json
        }
    }

    func explanation() -> String {
        switch self {
        case .text: "A numbered reading list with full credit lines and links."
        case .csv: "A spreadsheet with one row per image. Formula-like text is escaped."
        case .json: "A JSON array of records in contact sheet order."
        }
    }
}

nonisolated struct ImageCitationList {
    var format = ImageCitationFormat.text
    var includeFile = false
    var includeSize = false
    var includePersonal = false

    func records(_ images: [IndexedPhoto], audit: ImageAudit) -> [ImageCitation] {
        let chosen = images.filter { includePersonal || !$0.site.owned() }
        return chosen.enumerated().map { index, item in
            ImageCitation(item, number: index + 1, includeFile: includeFile,
                          header: includeSize ? audit.headers?[item.id] : nil)
        }
    }

    func serialize(_ records: [ImageCitation]) throws -> String {
        switch format {
        case .text: return records.map { $0.formatted() }.joined(separator: "\n\n")
        case .csv: return table(records)
        case .json:
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return String(decoding: try encoder.encode(records), as: UTF8.self)
        }
    }

    private func table(_ records: [ImageCitation]) -> String {
        var titles = ["Number", "Site", "Place", "Year", "Medium", "Caption", "Author", "License", "Source", "Rights URL"]
        if includeFile { titles.append("File") }
        if includeSize { titles += ["Width (px)", "Height (px)"] }
        let rows = records.map { $0.fields(includeFile: includeFile, includeSize: includeSize) }
        return ([titles] + rows).map(ChronicleTable.row).joined(separator: "\r\n") + "\r\n"
    }
}

nonisolated struct ImageCreditFile: FileDocument {
    static let readableContentTypes = ImageCitationFormat.allCases.map { $0.contentType() }
    let data: Data

    init(_ text: String) { data = Data(text.utf8) }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct ImageCreditExport: View {
    let images: [IndexedPhoto]
    let audit: ImageAudit
    @State private var options = ImageCitationList()
    @State private var document: ImageCreditFile?
    @State private var exporting = false
    @State private var feedback: String?

    var body: some View {
        let records = options.records(images, audit: audit)
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                overview(records.count)
                formatMenu()
                fields()
                if !records.isEmpty {
                    preview(records)
                    actions(records)
                }
                if let feedback { Text(feedback).font(ArchiveType.detail).foregroundStyle(Ink.muted) }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Export credits")
            .fileExporter(isPresented: $exporting, document: document, contentType: options.format.contentType(),
                          defaultFilename: "Afterlot-credits", onCompletion: finished)
    }

    private func overview(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text(count == 1 ? "1 citation" : "\(count) citations").font(Datum.heading)
            Text("Each entry includes the site, place, date, caption, attribution and available web links. Photos and notes stay on this device.")
                .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }
    }

    private func formatMenu() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Picker("Citation format", selection: $options.format) {
                ForEach(ImageCitationFormat.allCases) { type in Text(type.rawValue).tag(type) }
            }.pickerStyle(.segmented)
            Text(options.format.explanation()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func fields() -> some View {
        let personal = images.filter { $0.site.owned() }.count
        return VStack(alignment: .leading, spacing: Gap.s13) {
            Toggle("Image file names", isOn: $options.includeFile)
            if audit.headers != nil { Toggle("Pixel dimensions", isOn: $options.includeSize) }
            if personal > 0 {
                Divider()
                Toggle("Include personal images (\(personal))", isOn: $options.includePersonal)
                Text("These records may identify people or places. Review their captions and source addresses before sharing.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.sun)
            }
        }.padding(Gap.s16).plate()
    }

    private func preview(_ records: [ImageCitation]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Preview").eyebrow()
            if let text = try? options.serialize(Array(records.prefix(1))) {
                Text(verbatim: text).font(ArchiveType.detail).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s13).plate()
            }
            if records.count > 1 {
                NavigationLink("Review all citations") { review(records) }
            }
        }
    }

    private func review(_ records: [ImageCitation]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s14) {
                ForEach(records, id: \.number) { record in
                    Text(verbatim: record.formatted()).font(ArchiveType.secondary).textSelection(.enabled)
                    Divider()
                }
            }.insets().padding(.vertical, Datum.gutter)
        }.lotSurface().navigationTitle("Citations")
    }

    private func actions(_ records: [ImageCitation]) -> some View {
        VStack(spacing: Gap.s10) {
            Button("Save \(options.format.rawValue) file") { save(records) }.buttonStyle(LotPrimaryStyle())
            if options.format == .text, let text = try? options.serialize(records) {
                ShareLink(item: text) {
                    Label("Share text", systemImage: "square.and.arrow.up").frame(minHeight: Datum.minimumTarget)
                }
            }
        }
    }

    private func save(_ records: [ImageCitation]) {
        do {
            feedback = nil
            document = try ImageCreditFile(options.serialize(records))
            exporting = true
        } catch { feedback = error.localizedDescription }
    }

    private func finished(_ result: Result<URL, Error>) {
        document = nil
        switch result {
        case .success(let url): feedback = "Saved \(url.lastPathComponent)."
        case .failure(let error): feedback = error.localizedDescription
        }
    }
}
