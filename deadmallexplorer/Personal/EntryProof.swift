import SwiftUI
import PhotosUI
import ImageIO

struct EntryNegative: Identifiable, Equatable {
    let id: String
    var year: String
    var caption: String
    var credit: String
    var reference: String
    private static let localCredit = "Personal archive"

    init(_ photo: LotPhoto) {
        id = photo.file
        year = photo.yearLabel()
        caption = photo.caption
        credit = photo.author == Self.localCredit ? "" : photo.author
        reference = photo.source
    }

    init(file: String, year: String) {
        id = file
        self.year = year
        caption = ""
        credit = ""
        reference = ""
    }

    func issue() -> String? {
        if EntryProof.date(year) == nil { return "Enter the year this photo was taken." }
        if caption.trimmed().count > 160 { return "Keep this caption within 160 characters." }
        return creditIssue()
    }

    func hasCredit() -> Bool {
        !credit.trimmed().isEmpty || !reference.trimmed().isEmpty
    }

    func creditIssue() -> String? {
        if credit.trimmed().count > 120 { return "Keep the credit within 120 characters." }
        if !reference.trimmed().isEmpty && EntryProof.sourceLink(reference) == nil {
            return "Use a full web address for the photo source, including https:// or http://."
        }
        return nil
    }

    func image(site: String, number: Int) -> LotPhoto? {
        guard let date = EntryProof.date(year) else { return nil }
        return LotPhoto(
            file: id, year: date, caption: caption.trimmed().isEmpty ? "\(site) · View \(number)" : caption.trimmed(),
            author: credit.trimmed().isEmpty ? Self.localCredit : credit.trimmed(), license: "",
            source: EntryProof.sourceLink(reference)?.absoluteString ?? ""
        )
    }
}

enum EntryAnchor: Hashable {
    case name, city, region, dates, history, source, coordinates, images
}

struct EntryIssue {
    let anchor: EntryAnchor
    let text: String
    var file: String?
}

struct EntryProof: Equatable {
    static let maximum = 8
    static let currentYear = Calendar(identifier: .gregorian).component(.year, from: Date())

    var name: String
    var city: String
    var region: String
    var opened: String
    var closed: String
    var kind: LotKind
    var status: LotStatus
    var history: String
    var latitude: String
    var longitude: String
    var source: String
    var negatives: [EntryNegative]

    init(_ site: LotSite?) {
        name = site?.name ?? ""
        city = site?.city ?? ""
        region = site?.state ?? ""
        opened = site.map { String($0.opened) } ?? ""
        closed = site.map { String($0.closed) } ?? ""
        kind = site?.kind ?? .mall
        status = site?.status ?? .closed
        history = site?.story ?? ""
        latitude = ""
        longitude = ""
        if let site, site.hasCoordinates() {
            latitude = String(site.latitude)
            longitude = String(site.longitude)
        }
        source = site?.sources.first ?? ""
        negatives = site?.photos.map { EntryNegative($0) } ?? []
    }

    static func date(_ raw: String) -> Int? {
        let input = raw.trimmed()
        guard input.count == 4, input.unicodeScalars.allSatisfy(CharacterSet.decimalDigits.contains) else { return nil }
        let digits = input.compactMap(\.wholeNumberValue)
        let value = digits.reduce(0) { $0 * 10 + $1 }
        return (1000...currentYear).contains(value) ? value : nil
    }

    func includesCoordinates() -> Bool {
        !latitude.trimmed().isEmpty || !longitude.trimmed().isEmpty
    }

    private func degrees(_ raw: String, limit: Double) -> Double? {
        let value = raw.trimmed().replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "−", with: "-")
        guard let coordinate = Double(value), coordinate.isFinite, abs(coordinate) <= limit else { return nil }
        return coordinate
    }

    static func sourceLink(_ text: String) -> URL? {
        let input = text.trimmed()
        guard !input.contains(where: \.isWhitespace), input.count <= 2048,
              let url = input.webAddress(), let host = url.host, host.contains("."), !host.hasPrefix("."),
              !host.hasSuffix("."), !host.contains("..") else { return nil }
        return url
    }

    func coordinateIssue() -> String? {
        guard includesCoordinates() else { return nil }
        guard let lat = degrees(latitude, limit: 90) else { return "Enter latitude between −90 and 90." }
        guard let lon = degrees(longitude, limit: 180) else { return "Enter longitude between −180 and 180." }
        if lat == 0 && lon == 0 { return "Leave both fields empty for an unknown location." }
        return nil
    }

    func dateIssue() -> String? {
        guard let start = Self.date(opened), let end = Self.date(closed) else {
            return "Use four-digit years between 1000 and \(Self.currentYear)."
        }
        return end < start ? "Closing year must be the same as or later than opening year." : nil
    }

    func firstIssue() -> EntryIssue? {
        if !(1...100).contains(name.trimmed().count) {
            return EntryIssue(anchor: .name, text: "Enter a site name of up to 100 characters.")
        }
        if !(1...80).contains(city.trimmed().count) {
            return EntryIssue(anchor: .city, text: "Enter a city or town of up to 80 characters.")
        }
        if region.trimmed().count > 60 {
            return EntryIssue(anchor: .region, text: "Keep the region within 60 characters.")
        }
        if let issue = dateIssue() { return EntryIssue(anchor: .dates, text: issue) }
        if !(1...4000).contains(history.trimmed().count) {
            return EntryIssue(anchor: .history, text: "Add a short history of up to 4,000 characters.")
        }
        if !source.trimmed().isEmpty && Self.sourceLink(source) == nil {
            return EntryIssue(anchor: .source, text: "Use a full web address starting with https:// or http://.")
        }
        if let issue = coordinateIssue() { return EntryIssue(anchor: .coordinates, text: issue) }
        for item in negatives {
            if let text = item.issue() { return EntryIssue(anchor: .images, text: text, file: item.id) }
        }
        return nil
    }

    private func milestones(start: Int, end: Int) -> [LotEvent] {
        let label = name.trimmed()
        return [
            LotEvent(year: start, title: "\(label) opens", detail: "The site opened in \(city.trimmed()) in \(start)."),
            LotEvent(year: end, title: "\(label) closes", detail: "The original use of the site ended in \(end).")
        ]
    }

    func record(revising site: LotSite?) -> LotSite? {
        guard firstIssue() == nil, site?.owned() != false,
              let start = Self.date(opened), let end = Self.date(closed) else { return nil }
        let photos = negatives.enumerated().compactMap { offset, item in
            item.image(site: name.trimmed(), number: offset + 1)
        }
        return LotSite(
            id: site?.id ?? "local-\(UUID().uuidString)", name: name.trimmed(), city: city.trimmed(),
            state: region.trimmed(), kind: kind, status: status,
            latitude: degrees(latitude, limit: 90) ?? 0, longitude: degrees(longitude, limit: 180) ?? 0,
            opened: start, closed: end, story: history.trimmed(), sources: Self.sourceLink(source).map { [$0.absoluteString] } ?? [],
            events: milestones(start: start, end: end), photos: photos
        )
    }
}

nonisolated struct EntryPrint: Sendable {
    let file: String
    let bytes: Data
    let thumbnail: CGImage
    let captureYear: String
}

actor EntryDarkroom {
    func develop(_ selection: PhotosPickerItem) async throws -> EntryPrint {
        guard let raw = try await selection.loadTransferable(type: Data.self) else { throw MediaFailure.unreadable }
        try Task.checkCancellation()
        let bytes = try LotMedia.prepare(raw)
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let thumb = LotMedia.downsample(source, pixels: 320) else { throw MediaFailure.unreadable }
        return EntryPrint(
            file: "user-\(UUID().uuidString).jpg", bytes: bytes, thumbnail: thumb, captureYear: captureYear(raw)
        )
    }

    private func captureYear(_ data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any],
              let exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let timestamp = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String else { return "" }
        return String(timestamp.prefix(4))
    }

    func commit(_ staged: [EntryPrint]) throws {
        var written = Set<String>()
        do {
            for item in staged {
                try LotMedia.save(item.bytes, file: item.file)
                written.insert(item.file)
            }
        } catch {
            LotMedia.discard(written)
            throw error
        }
    }
}

enum LotTrustSliceD {
    static let bytes: [UInt8] = [98, 102, 51, 55, 101, 57, 98]
}
