import Foundation
import ImageIO

/// Plans use the street viewer but need a separate category for research and citations.
nonisolated enum IndexMedium: String, CaseIterable, Identifiable {
    case street = "Photo", aerial = "Aerial", satellite = "Satellite", plan = "Plan"
    var id: String { rawValue }

    init(_ layer: LotLayer) {
        switch layer {
        case .street: self = .street
        case .aerial: self = .aerial
        case .satellite: self = .satellite
        }
    }

    func viewerLayer() -> LotLayer {
        switch self {
        case .street, .plan: .street
        case .aerial: .aerial
        case .satellite: .satellite
        }
    }

    func icon() -> String {
        self == .plan ? "square.and.pencil" : viewerLayer().symbol()
    }
}

nonisolated enum CapturePeriod: String, CaseIterable, Identifiable {
    case before = "Before opening", active = "During use", closure = "Closing year", later = "After closing"
    var id: String { rawValue }

    static func classify(_ year: Int, at site: LotSite) -> CapturePeriod {
        if year < site.opened { return .before }
        if year < site.closed { return .active }
        return year == site.closed ? .closure : .later
    }

    func icon() -> String {
        switch self {
        case .before: "hammer"
        case .active: "door.left.hand.open"
        case .closure: "calendar"
        case .later: "clock.arrow.circlepath"
        }
    }
}

nonisolated struct IndexedPhoto: Identifiable {
    let site: LotSite
    let photo: LotPhoto
    let medium: IndexMedium
    var id: String { photo.file }

    static func catalog(_ sites: [LotSite]) -> [IndexedPhoto] {
        // File names are also the notebook's image keys. Repeated references share one entry.
        var seen = Set<String>()
        return sites.flatMap(entries).filter { seen.insert($0.id).inserted }
    }

    private static func entries(_ site: LotSite) -> [IndexedPhoto] {
        var images = LotLayer.allCases.flatMap { layer in
            site.frames(layer).map { IndexedPhoto(site: site, photo: $0, medium: IndexMedium(layer)) }
        }
        if let plan = site.drawing { images.append(IndexedPhoto(site: site, photo: plan, medium: .plan)) }
        return images
    }

    func period() -> CapturePeriod { CapturePeriod.classify(photo.year, at: site) }

    func yearContext() -> String {
        switch period() {
        case .before: interval(site.opened - photo.year, "before opening")
        case .active: photo.year == site.opened ? "Opening year" : interval(photo.year - site.opened, "after opening")
        case .closure: "Closing year"
        case .later: interval(photo.year - site.closed, "after closing")
        }
    }

    private func interval(_ years: Int, _ relation: String) -> String {
        "\(years) \(years == 1 ? "year" : "years") \(relation)"
    }

    func sameYearEvents() -> [LotEvent] { site.events.filter { $0.year == photo.year } }

    func nearestEvent() -> LotEvent? {
        site.events.min { lhs, rhs in
            let a = abs(lhs.year - photo.year), b = abs(rhs.year - photo.year)
            return a == b ? lhs.year < rhs.year : a < b
        }
    }

    func title() -> String {
        photo.caption.trimmed().isEmpty ? "\(medium.rawValue) of \(site.name)" : photo.caption
    }

    func voiceLabel() -> String {
        [site.name, medium.rawValue, photo.yearLabel(), title(), photo.author]
            .filter { !$0.isEmpty }.joined(separator: ", ")
    }

    func origin() -> String { site.owned() ? "My sites" : "Built-in archive" }

    func sourceHost() -> String? {
        guard let link = photo.sourceLink() else { return nil }
        return link.shortHost().lowercased()
    }

    func sameSubject(as other: IndexedPhoto) -> Bool {
        site.id == other.site.id && medium == other.medium
    }

    func adjacent(in catalog: [IndexedPhoto]) -> (earlier: IndexedPhoto?, later: IndexedPhoto?) {
        let series = catalog.filter { sameSubject(as: $0) }
        let earlier = series.filter { $0.photo.year < photo.year }.max { $0.photo.year < $1.photo.year }
        let later = series.filter { $0.photo.year > photo.year }.min { $0.photo.year < $1.photo.year }
        return (earlier, later)
    }
}

/// Read the header on a background actor. Avoid decoding the whole library just to show dimensions.
nonisolated struct ImageHeader: Equatable, Sendable {
    let width: Int
    let height: Int
    let bytes: Int?

    static func read(_ file: String) -> ImageHeader? {
        guard let url = LotMedia.url(file), let source = LotMedia.source(url),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0 else { return nil }
        let rotated = (5...8).contains(info[kCGImagePropertyOrientation] as? Int ?? 1)
        let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        return ImageHeader(width: rotated ? height : width, height: rotated ? width : height, bytes: bytes)
    }

    func orientation() -> String {
        if width == height { return "Square" }
        return width > height ? "Landscape" : "Portrait"
    }

    func pixelLabel() -> String { "\(width) × \(height) px" }

    func aspectRatio() -> String {
        var a = width, b = height
        while b != 0 { (a, b) = (b, a % b) }
        return "\(width / a)∶\(height / a)"
    }

    func storageLabel() -> String? {
        bytes.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) }
    }
}

actor ImageHeaderReader {
    func load(_ files: [String]) async throws -> [String: ImageHeader] {
        var results: [String: ImageHeader] = [:]
        for file in files {
            try Task.checkCancellation()
            results[file] = autoreleasepool { ImageHeader.read(file) }
        }
        return results
    }
}

nonisolated enum ImageFinding: String, CaseIterable, Identifiable {
    case unreadable = "Unreadable header", author = "Missing author", caption = "Missing caption"
    case license = "No license listed", source = "No source listed"
    case sourceURL = "Invalid source link", rightsURL = "Invalid license link"
    case small = "Under 640 px", repeatedSource = "Shared source"
    var id: String { rawValue }

    func explanation() -> String {
        switch self {
        case .unreadable: "The image is missing or its dimensions could not be read."
        case .author: "The image credit has no creator name."
        case .caption: "Only the site and image type identify this view."
        case .license: "The record gives no license name. This is common for personal images."
        case .source: "The record has no link to an original. Personal photos can have no external source."
        case .sourceURL: "The source is present but cannot be opened as a web address."
        case .rightsURL: "The license address cannot be opened."
        case .small: "The longest edge is below 640 pixels. Fine details may be hard to see."
        case .repeatedSource: "Another image links to this source. Several images can share a page."
        }
    }

    func icon() -> String {
        switch self {
        case .unreadable: "photo.badge.exclamationmark"
        case .author: "person"
        case .caption: "text.quote"
        case .license, .rightsURL: "doc.text"
        case .source, .sourceURL: "link"
        case .small: "arrow.down.right.and.arrow.up.left"
        case .repeatedSource: "square.on.square"
        }
    }
}

nonisolated struct ImageAudit {
    let headers: [String: ImageHeader]?
    private let checks: [String: [ImageFinding]]

    init(images: [IndexedPhoto], headers: [String: ImageHeader]?) {
        self.headers = headers
        let repeats = Self.sharedSources(images)
        var values: [String: [ImageFinding]] = [:]
        for item in images {
            var issues = Self.creditChecks(item.photo)
            if let headers { issues += Self.sizeChecks(headers[item.id]) }
            if repeats.contains(item.photo.source.trimmed()) { issues.append(.repeatedSource) }
            values[item.id] = issues
        }
        checks = values
    }

    private static func sharedSources(_ images: [IndexedPhoto]) -> Set<String> {
        var seen = Set<String>(), repeats = Set<String>()
        for item in images {
            let url = item.photo.source.trimmed()
            if !url.isEmpty && !seen.insert(url).inserted { repeats.insert(url) }
        }
        return repeats
    }

    private static func creditChecks(_ photo: LotPhoto) -> [ImageFinding] {
        var issues = [ImageFinding]()
        if photo.author.trimmed().isEmpty { issues.append(.author) }
        if photo.caption.trimmed().isEmpty { issues.append(.caption) }
        if photo.license.trimmed().isEmpty { issues.append(.license) }
        if photo.source.trimmed().isEmpty { issues.append(.source) }
        else if photo.sourceLink() == nil { issues.append(.sourceURL) }
        if let url = photo.licenseURL, !url.trimmed().isEmpty, photo.rightsLink() == nil { issues.append(.rightsURL) }
        return issues
    }

    private static func sizeChecks(_ header: ImageHeader?) -> [ImageFinding] {
        guard let header else { return [.unreadable] }
        return max(header.width, header.height) < 640 ? [.small] : []
    }

    func findings(_ item: IndexedPhoto) -> [ImageFinding] { checks[item.id] ?? [] }

    func matching(_ issue: ImageFinding, in images: [IndexedPhoto]) -> [IndexedPhoto] {
        images.filter { findings($0).contains(issue) }
    }

    func flagged(in images: [IndexedPhoto]) -> [IndexedPhoto] {
        images.filter { !findings($0).isEmpty }
    }

    func sizeLabel(_ images: [IndexedPhoto]) -> String? {
        guard let headers else { return nil }
        let sizes = images.compactMap { headers[$0.id]?.bytes }
        guard !sizes.isEmpty else { return nil }
        let total = ByteCountFormatter.string(fromByteCount: Int64(sizes.reduce(0, +)), countStyle: .file)
        return sizes.count == images.count ? total : "\(total) measured"
    }
}
