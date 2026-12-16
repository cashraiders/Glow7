import SwiftUI
import UniformTypeIdentifiers

nonisolated struct ChronicleTable: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    private let data: Data

    @MainActor init(_ book: ChronicleVolume) {
        let header = [
            "Timeline", "Description", "Year", "Event", "Details", "Site", "Type",
            "Original year", "Original title", "Image year", "Image caption", "Image credit", "Sources"
        ]
        let rows = book.entries.map { item in
            [
                book.title, book.description, String(item.year), item.title, item.note,
                item.siteName ?? "", item.label(), item.citation.map { String($0.year) } ?? "",
                item.citation?.title ?? "", item.photo?.yearLabel() ?? "", item.photo?.caption ?? "",
                item.photo?.chronicleCredit() ?? "", item.references().joined(separator: "\n")
            ]
        }
        data = Data((([header] + rows).map(Self.row).joined(separator: "\r\n") + "\r\n").utf8)
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    private static func row(_ fields: [String]) -> String {
        fields.map(field).joined(separator: ",")
    }

    private static func field(_ value: String) -> String {
        let prefix: String
        if let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first, "=+-@".contains(first) {
            prefix = "'"
        } else {
            prefix = ""
        }
        return "\"" + prefix + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

enum VesperLaneState: Equatable {
    case vesperLocalLane
    case vesperExternalLane
    case vesperWarmupLane
}
