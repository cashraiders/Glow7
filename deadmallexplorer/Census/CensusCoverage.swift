import Foundation

struct CensusLinks {
    let notes: Set<String>
    let collected: Set<String>
    let timelines: Set<String>
    let savedPhotos: Set<String>

    init(book: LotNotebook, ledger: ChronicleLedger) {
        notes = Set(book.notes.map(\.siteID))
        collected = Set(book.folders.flatMap(\.ids))
        timelines = Set(ledger.find().flatMap { $0.entries.compactMap(\.siteID) })
        savedPhotos = book.frameIDs
    }
}

enum CensusCoverage: String, CaseIterable {
    case location = "Mapped location", sources = "History sources", sequence = "Multiple event years"
    case comparison = "Comparable views", original = "Images during use", later = "Images after closure"
    case annotated = "Site notes", collected = "In a collection", illustrated = "Bookmarked images"
    case timeline = "In a timeline"

    func includes(_ site: LotSite, links: CensusLinks) -> Bool {
        switch self {
        case .location: site.hasCoordinates()
        case .sources: !site.sourceLinks().isEmpty
        case .sequence: Set(site.events.map(\.year)).count >= 2
        case .comparison: site.firstPair() != nil
        case .original: site.withDrawings().contains { TimePhase.operating.includes(site, in: $0.year) }
        case .later: site.withDrawings().contains { $0.year >= site.closed }
        case .annotated: links.notes.contains(site.id)
        case .collected: links.collected.contains(site.id)
        case .illustrated: site.withDrawings().contains { links.savedPhotos.contains($0.file) }
        case .timeline: links.timelines.contains(site.id)
        }
    }

    func guide() -> String {
        switch self {
        case .location: "Coordinates are required to place a site in the atlas."
        case .sources: "At least one history source has a web address. Image credits are separate."
        case .sequence: "The site history records events in at least two distinct years."
        case .comparison: "At least two images belong to the same layer."
        case .original: "At least one image dates from opening through the year before closure."
        case .later: "At least one image is dated to the closure year or later."
        case .annotated: "A personal note is attached to the site or one of its images."
        case .collected: "The site belongs to at least one of your collections."
        case .illustrated: "At least one image from the site is saved to your library."
        case .timeline: "At least one entry in your timelines links to this site."
        }
    }

    func personal() -> Bool {
        switch self {
        case .annotated, .collected, .illustrated, .timeline: true
        default: false
        }
    }
}

struct CensusCheck: Identifiable {
    let field: CensusCoverage
    let present: [LotSite]
    let missing: [LotSite]
    var id: String { field.rawValue }

    init(_ field: CensusCoverage, sites: [LotSite], links: CensusLinks) {
        self.field = field
        var yes = [LotSite](), no = [LotSite]()
        for site in sites {
            if field.includes(site, links: links) { yes.append(site) }
            else { no.append(site) }
        }
        present = yes
        missing = no
    }

    func ratio() -> Double {
        Double(present.count) / Double(max(1, present.count + missing.count))
    }

    func percentage() -> String {
        ratio().formatted(.percent.precision(.fractionLength(0)))
    }

    func row() -> [String] {
        [id, String(present.count), String(missing.count), percentage(), missing.map(\.name).joined(separator: "\n")]
    }
}

struct CensusAudit {
    let checks: [CensusCheck]

    init(sites: [LotSite], links: CensusLinks) {
        checks = CensusCoverage.allCases.map { CensusCheck($0, sites: sites, links: links) }
    }

    func section(personal: Bool, gapsOnly: Bool) -> [CensusCheck] {
        checks.filter { $0.field.personal() == personal && (!gapsOnly || !$0.missing.isEmpty) }
    }

    func rows() -> [[String]] {
        [["Coverage", "Present", "Missing", "Percentage", "Sites missing this item"]] + checks.map { $0.row() }
    }

    func openCount() -> Int {
        checks.reduce(0) { $0 + $1.missing.count }
    }
}

struct CensusSnapshot {
    let sites: [LotSite]

    func places() -> Int {
        Set(sites.map { $0.place().lowercased() }).count
    }

    func bounds() -> String {
        let dates = sites.flatMap { [$0.opened, $0.closed] + $0.events.map(\.year) + $0.withDrawings().map(\.year) }
        guard let lower = dates.min(), let upper = dates.max() else { return "No dates" }
        return lower == upper ? String(lower) : "\(lower)–\(upper)"
    }

    func summary(_ title: String) -> String {
        let counts = CensusMetric.allCases.map { "\($0.rawValue) · \($0.formatted($0.value(sites)))" }
        let entries = ShelfOrder.alphabetical.arrange(sites).map { "\($0.name) · \($0.place()) · \($0.lifespan())" }
        return (["Afterlot · \(title)", bounds(), "Places · \(places())"] + counts + [""] + entries).joined(separator: "\n")
    }

    func siteRows() -> [[String]] {
        let titles = ["Site", "Place", "Type", "Status", "Opened", "Closed", "Years in use", "Events", "Images", "Sources"]
        return [titles] + ShelfOrder.alphabetical.arrange(sites).map { site in
            [site.name, site.place(), site.typeName(), site.status.description(),
             String(site.opened), String(site.closed), String(site.span()), String(site.events.count),
             String(site.withDrawings().count), site.sourceLinks().map(\.absoluteString).joined(separator: "\n")]
        }
    }
}
