import SwiftUI
import UniformTypeIdentifiers

/// A portable set of timelines. Referenced photos stay in the local archive.
nonisolated struct TimelinePackage: Codable, FileDocument {
    static let readableContentTypes = [UTType.json]
    static let maximum = 16 * 1024 * 1024
    let schema: Int
    let timelines: [ChronicleVolume]

    init(timelines: [ChronicleVolume]) {
        schema = 1
        self.timelines = timelines
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self = try Self.parse(data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        try FileWrapper(regularFileWithContents: encoded())
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let bytes = try encoder.encode(self)
        guard bytes.count <= Self.maximum else { throw CocoaError(.fileWriteOutOfSpace) }
        return bytes
    }

    static func parse(_ bytes: Data) throws -> Self {
        guard bytes.count <= maximum else { throw CocoaError(.fileReadTooLarge) }
        let package = try JSONDecoder().decode(Self.self, from: bytes)
        try package.validate()
        return package
    }

    static var deviceURL: URL { LotMedia.folder().appendingPathComponent("TimelineBackup.json") }

    func keepOnDevice() throws {
        try FileManager.default.createDirectory(at: LotMedia.folder(), withIntermediateDirectories: true)
        try encoded().write(to: Self.deviceURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func eraseBackup() throws {
        if FileManager.default.fileExists(atPath: deviceURL.path) { try FileManager.default.removeItem(at: deviceURL) }
    }

    static func read(_ url: URL) throws -> Self {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        return try parse(input.read(upToCount: maximum + 1) ?? Data())
    }

    func validate() throws {
        guard schema == 1, !timelines.isEmpty, timelines.count <= 1000,
              Set(timelines.map(\.id)).count == timelines.count else { throw CocoaError(.fileReadCorruptFile) }
        for book in timelines {
            guard ChronicleWords.valid(book.title, limit: ChronicleWords.nameLimit),
                  book.description.count <= ChronicleWords.summaryLimit,
                  Set(book.entries.map(\.id)).count == book.entries.count,
                  book.entries.map(\.year) == book.entries.map(\.year).sorted() else { throw CocoaError(.fileReadCorruptFile) }
            for event in book.entries {
                guard (1000...9999).contains(event.year),
                      ChronicleWords.valid(event.title, limit: ChronicleWords.nameLimit),
                      event.note.count <= ChronicleWords.noteLimit,
                      event.photo.map({ LotMedia.isValidName($0.file) }) ?? true,
                      event.references().allSatisfy({ $0.webAddress() != nil }) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
        }
    }
}

struct TimelineTransfer: View {
    @Environment(ChronicleLedger.self) private var ledger
    @State private var document: TimelinePackage?
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: TimelinePackage?
    @State private var status: String?
    @State private var busy = false
    @State private var hasBackup = FileManager.default.fileExists(atPath: TimelinePackage.deviceURL.path)
    @State private var replacing = false

    private func exportLocal() {
        let copy = TimelinePackage(timelines: ledger.find())
        do {
            try copy.keepOnDevice()
            hasBackup = true
            status = "Saved " + ChronicleWords.volumes(copy.timelines.count) + " on this device."
        } catch { status = "Could not write a backup. Check device storage and size." }
    }

    private func read(_ result: Result<URL, Error>) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let url = try result.get()
                pending = try await Task.detached { try TimelinePackage.read(url) }.value
            } catch { status = "Choose an Afterlot timeline file up to 16 MB. Nothing was changed." }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Timeline backups").eyebrow()
            Text("JSON includes events, notes and source links. Photos stay on this device. Existing timelines are kept when importing.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Button {
                document = TimelinePackage(timelines: ledger.find())
                exporting = true
            } label: { GuideLine(icon: "square.and.arrow.up", title: "Export timelines", detail: "JSON · up to 16 MB") }
                .plate().disabled(ledger.count == 0).opacity(ledger.count == 0 ? 0.5 : 1)
            Button { importing = true } label: { GuideLine(icon: "square.and.arrow.down", title: "Import timelines") }.plate()
            Button {
                if hasBackup { replacing = true } else { exportLocal() }
            } label: {
                GuideLine(icon: "internaldrive", title: hasBackup ? "Replace device backup" : "Keep a device backup",
                          detail: "One JSON copy, erased with personal data")
            }.plate().disabled(ledger.count == 0).opacity(ledger.count == 0 ? 0.5 : 1)
            if hasBackup {
                Button { read(.success(TimelinePackage.deviceURL)) } label: {
                    GuideLine(icon: "arrow.counterclockwise", title: "Import device backup")
                }.plate()
            }
            if busy { ProgressView("Reading timelines") }
            if let status { Text(status).font(ArchiveType.detail).accessibilityIdentifier("transfer.status") }
        }
        .buttonStyle(LotPress()).disabled(busy)
        .onChange(of: ledger.revision) { hasBackup = FileManager.default.fileExists(atPath: TimelinePackage.deviceURL.path) }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Afterlot") { result in
            do { status = "Saved " + (try result.get()).lastPathComponent }
            catch { status = "Could not export. Check the destination and file size." }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], onCompletion: read)
        .alert("Replace the previous backup?", isPresented: $replacing) {
            Button("Replace", role: .destructive, action: exportLocal)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Import timelines?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { package in
            Button("Import") {
                do {
                    let count = try ledger.merge(package)
                    status = "Imported \(ChronicleWords.volumes(count)). Skipped \(package.timelines.count - count) already on this device."
                } catch { status = "Import failed. Check device storage. Your timelines are unchanged." }
            }
            Button("Cancel", role: .cancel) {}
        } message: { package in
            Text("\(ChronicleWords.volumes(package.timelines.count)) in this file. Matching IDs will be skipped.")
        }
    }
}
