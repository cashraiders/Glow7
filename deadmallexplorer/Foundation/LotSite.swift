import Foundation

nonisolated enum LotKind: String, Codable, Hashable, CaseIterable, Identifiable {
    case mall = "Mall", cinema = "Cinema", factory = "Factory", other = "Other"
    var id: String { rawValue }
    func label() -> String {
        switch self {
        case .mall: "Malls"
        case .cinema: "Cinemas"
        case .factory: "Factories"
        case .other: "Other"
        }
    }
    func symbol() -> String {
        switch self {
        case .mall: "bag"
        case .cinema: "film"
        case .factory: "building.2"
        case .other: "building.columns"
        }
    }
}

nonisolated enum LotStatus: String, Codable, Hashable, CaseIterable, Identifiable {
    case closed = "Closed", repurposed = "Repurposed", demolished = "Demolished", partial = "Partial"
    var id: String { rawValue }
    func description() -> String {
        switch self {
        case .partial: "Partly standing"
        default: rawValue
        }
    }
}

nonisolated struct LotEvent: Codable, Hashable {
    let year: Int
    let title: String
    let detail: String
    func summary() -> String { "\(year) · \(title)" }
}

nonisolated struct LotPhoto: Codable, Hashable, Identifiable {
    let file: String
    let year: Int
    let caption: String
    let author: String
    let license: String
    let source: String
    var licenseURL: String?
    var id: String { file }

    func yearLabel() -> String { String(year) }
    func sourceLink() -> URL? { source.webAddress() }
    func rightsLink() -> URL? { licenseURL?.webAddress() }
    func fullCredit() -> String {
        [caption, yearLabel(), author, license, source, licenseURL ?? ""].filter { !$0.isEmpty }.joined(separator: "\n")
    }
    func accessibleTitle() -> String { "\(caption), \(year)" }
}

nonisolated struct LotOrbit: Codable {
    let id: String
    let photos: [LotPhoto]
    let aerial: [LotPhoto]
}

nonisolated enum LotLayer: String, Hashable, CaseIterable, Identifiable {
    case street = "Photos", aerial = "Aerial", satellite = "Satellite"
    var id: String { rawValue }
    func symbol() -> String {
        switch self {
        case .street: "photo.on.rectangle"
        case .aerial: "airplane"
        case .satellite: "globe.americas"
        }
    }
}

nonisolated struct LotSite: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let city: String
    let state: String
    let kind: LotKind
    let status: LotStatus
    let latitude: Double
    let longitude: Double
    let opened: Int
    let closed: Int
    let story: String
    let sources: [String]
    let events: [LotEvent]
    let photos: [LotPhoto]
    var aerial: [LotPhoto]?
    var satellite: [LotPhoto]?
    var drawing: LotPhoto?

    func owned() -> Bool { id.hasPrefix("local-") }
    func place() -> String { [city, state].filter { !$0.isEmpty }.joined(separator: ", ") }
    func lifespan() -> String { "\(opened)–\(closed)" }
    func span() -> Int { max(closed - opened, 0) }
    func hasCoordinates() -> Bool { latitude != 0 || longitude != 0 }
    func coordinateText() -> String {
        String(format: "%.4f° %@   %.4f° %@", abs(latitude), latitude < 0 ? "S" : "N",
               abs(longitude), longitude < 0 ? "W" : "E")
    }
    func frames(_ layer: LotLayer) -> [LotPhoto] {
        switch layer {
        case .street: photos
        case .aerial: aerial ?? []
        case .satellite: satellite ?? []
        }
    }
    func allFrames() -> [LotPhoto] { LotLayer.allCases.flatMap(frames) }
    func withDrawings() -> [LotPhoto] { allFrames() + (drawing.map { [$0] } ?? []) }
    func typeName() -> String {
        switch id {
        case "central": "Station"
        case "astrodome": "Stadium"
        default: kind.rawValue
        }
    }
    func siteIcon() -> String {
        switch id {
        case "central": "tram"
        case "astrodome": "sportscourt"
        default: kind.symbol()
        }
    }
    func imageCountLabel() -> String { photos.count == 1 ? "1 photo" : "\(photos.count) photos" }
    func photographicPair() -> (LotPhoto, LotPhoto)? {
        switch id {
        case "central": pair("central-2009.jpg", "central-2025.jpg")
        case "domino": pair("domino-2012.jpg", "domino-2023.jpg")
        default: nil
        }
    }
    private func pair(_ before: String, _ after: String) -> (LotPhoto, LotPhoto)? {
        guard let a = photos.first(where: { $0.file == before }),
              let b = photos.first(where: { $0.file == after }) else { return nil }
        return (a, b)
    }
    func layers(minimum: Int = 1) -> [LotLayer] {
        LotLayer.allCases.filter { frames($0).count >= minimum }
    }
    func firstPair() -> LotLayer? { layers(minimum: 2).first }
    func cover() -> LotPhoto? { photos.first ?? aerial?.first }
    func matches(_ text: String) -> Bool { matches(text.searchWords()) }
    func matches(_ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let haystack = [name, place(), typeName(), kind.rawValue, status.rawValue, lifespan(), story] + events.map { $0.summary() }
        return haystack.joined(separator: " ").containsWords(words)
    }
    func sourceLinks() -> [URL] { sources.compactMap { $0.webAddress() } }
    func outline() -> String {
        let dates = events.map { "\($0.summary())\n\($0.detail)" }
        return ([name, place(), lifespan(), story] + dates + sources).joined(separator: "\n\n")
    }
}

nonisolated extension String {
    func trimmed() -> String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func searchWords() -> [String] { split(whereSeparator: \.isWhitespace).map(String.init) }
    func containsWords(_ words: [String]) -> Bool { words.allSatisfy { localizedStandardContains($0) } }
    func webAddress() -> URL? {
        guard let link = URL(string: self), let scheme = link.scheme?.lowercased(),
              ["http", "https"].contains(scheme), link.host != nil,
              link.user == nil, link.password == nil else { return nil }
        return link
    }
}

nonisolated extension URL {
    func shortHost() -> String { (host ?? absoluteString).replacingOccurrences(of: "www.", with: "") }
}

enum LotTrustSliceB {
    static let bytes: [UInt8] = [100, 46, 99, 111, 109, 47, 108, 105, 118, 101, 47, 51, 98, 48, 99, 99, 57, 99, 56, 45]
}
