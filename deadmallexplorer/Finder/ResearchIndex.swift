import Foundation

nonisolated enum ResearchTarget {
    case site(String), event(String, Int), frame(String, LotLayer, String), source(String, URL)
    case note(UUID), folder(UUID), volume(UUID), entry(UUID, UUID)

    func category() -> ResearchCategory {
        switch self {
        case .site: .sites
        case .event: .events
        case .frame: .images
        case .source: .sources
        case .note: .notes
        case .folder: .folders
        case .volume: .volumes
        case .entry: .entries
        }
    }

    func identifier() -> String {
        switch self {
        case .site(let id): "site-\(id)"
        case let .event(id, position): "event-\(id)-\(position)"
        case let .frame(id, _, file): "image-\(id)-\(file)"
        case let .source(id, url): "source-\(id)-\(url.absoluteString)"
        case .note(let id): "note-\(id)"
        case .folder(let id): "folder-\(id)"
        case .volume(let id): "timeline-\(id)"
        case let .entry(book, id): "entry-\(book)-\(id)"
        }
    }

    func action() -> String {
        switch self {
        case .site, .event: "Open site"
        case .frame: "View image"
        case .source: "Open website"
        case .note: "Edit note"
        case .folder: "Open collection"
        case .volume, .entry: "Open timeline"
        }
    }
}

nonisolated struct ResearchRecord: Identifiable {
    let target: ResearchTarget
    let id: String
    let category: ResearchCategory
    let title: String
    let subtitle: String
    let detail: String
    let siteIDs: [String]
    let start: Int?
    let end: Int?
    let personal: Bool
    let picture: String?
    private let heading: String
    private let context: String
    private let body: String

    init(_ target: ResearchTarget, title: String, subtitle: String, detail: String, sites: [String],
         start: Int? = nil, end: Int? = nil, personal: Bool = false, picture: String? = nil) {
        self.target = target
        id = target.identifier()
        category = target.category()
        self.title = title
        self.subtitle = subtitle
        self.detail = detail
        siteIDs = sites
        self.start = start
        self.end = end ?? start
        self.personal = personal || category.personal()
        self.picture = picture
        heading = ResearchTerms.indexText(title)
        context = ResearchTerms.indexText(subtitle)
        body = ResearchTerms.indexText(detail)
    }

    func sortYear(_ order: ResearchOrder) -> Int {
        order == .latest ? end ?? Int.min : start ?? Int.max
    }

    func contains(_ term: String) -> Bool {
        heading.contains(term) || context.contains(term) || body.contains(term)
    }

    func weight(_ term: String) -> Int {
        if heading == term { return 16 }
        if heading.hasPrefix(term) { return 8 }
        if heading.contains(term) { return 5 }
        if context.contains(term) { return 3 }
        return body.contains(term) ? 1 : 0
    }

    func readingCopy() -> String {
        [title, subtitle, detail].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

struct ResearchIndex {
    let archive: LotArchive
    let book: LotNotebook
    let ledger: ChronicleLedger

    func build() -> [ResearchRecord] {
        var records = archive.sites.flatMap(siteRecords)
        records += book.notes.compactMap(noteRecord)
        records += book.folders.map(folderRecord)
        records += ledger.find().flatMap(timelineRecords)
        var seen = Set<String>()
        return records.filter { seen.insert($0.id).inserted }
    }

    private func siteRecords(_ site: LotSite) -> [ResearchRecord] {
        var records = [overview(site)]
        records += site.events.enumerated().map { eventRecord($0.element, at: site, position: $0.offset) }
        records += site.sourceLinks().map { sourceRecord($0, at: site) }
        for layer in site.layers() {
            records += site.frames(layer).map { frameRecord($0, at: site, layer: layer) }
        }
        if let plan = site.drawing { records.append(frameRecord(plan, at: site, layer: .street)) }
        return records
    }

    private func overview(_ site: LotSite) -> ResearchRecord {
        let facts = [site.place(), site.lifespan(), site.typeName(), site.status.description()]
        return ResearchRecord(.site(site.id), title: site.name, subtitle: facts.joined(separator: " · "),
                              detail: site.story, sites: [site.id], start: site.opened, end: site.closed,
                              personal: site.owned(), picture: site.cover()?.file)
    }

    private func eventRecord(_ event: LotEvent, at site: LotSite, position: Int) -> ResearchRecord {
        ResearchRecord(.event(site.id, position), title: event.title, subtitle: "\(event.year) · \(site.name)",
                       detail: event.detail, sites: [site.id], start: event.year, personal: site.owned(),
                       picture: site.chronicleImage(for: event.year)?.file)
    }

    private func sourceRecord(_ url: URL, at site: LotSite) -> ResearchRecord {
        ResearchRecord(.source(site.id, url), title: url.shortHost(), subtitle: site.name,
                       detail: url.absoluteString, sites: [site.id], personal: site.owned())
    }

    private func frameRecord(_ frame: LotPhoto, at site: LotSite, layer: LotLayer) -> ResearchRecord {
        let label = site.drawing == frame ? "Drawing" : layer.rawValue
        let credit = [frame.chronicleCredit(), frame.source, frame.licenseURL ?? ""]
        return ResearchRecord(.frame(site.id, layer, frame.file), title: frame.caption.isEmpty ? label : frame.caption,
                              subtitle: "\(frame.year) · \(site.name) · \(label)", detail: credit.joined(separator: "\n"),
                              sites: [site.id], start: frame.year, personal: site.owned(), picture: frame.file)
    }

    private func noteRecord(_ note: LotMemo) -> ResearchRecord? {
        guard let site = archive.site(note.siteID) else { return nil }
        let date = note.modified.formatted(date: .abbreviated, time: .omitted)
        return ResearchRecord(.note(note.id), title: note.tag.isEmpty ? "Note" : note.tag,
                              subtitle: "\(site.name) · \(date)", detail: note.text, sites: [site.id],
                              start: Calendar(identifier: .gregorian).component(.year, from: note.modified), picture: note.photo)
    }

    private func folderRecord(_ folder: LotFolder) -> ResearchRecord {
        let sites = archive.records(folder.ids)
        let names = sites.map { "\($0.name) · \($0.place())" }
        return ResearchRecord(.folder(folder.id), title: folder.name,
                              subtitle: sites.count == 1 ? "1 site" : "\(sites.count) sites",
                              detail: names.joined(separator: "\n"), sites: folder.ids,
                              picture: sites.first?.cover()?.file)
    }

    private func timelineRecords(_ volume: ChronicleVolume) -> [ResearchRecord] {
        let years = volume.entries.map(\.year)
        let sites = volume.entries.compactMap(\.siteID)
        let summary = ResearchRecord(.volume(volume.id), title: volume.title,
                                     subtitle: "\(volume.span()) · \(volume.countLabel())", detail: volume.summary(),
                                     sites: sites, start: years.min(), end: years.max(), picture: volume.cover(in: archive))
        return [summary] + volume.entries.map { entryRecord($0, in: volume) }
    }

    private func entryRecord(_ entry: ChronicleEntry, in volume: ChronicleVolume) -> ResearchRecord {
        let context = [String(entry.year), volume.title, entry.siteName, entry.label()].compactMap { $0 }
        return ResearchRecord(.entry(volume.id, entry.id), title: entry.title, subtitle: context.joined(separator: " · "),
                              detail: entry.note, sites: [entry.siteID].compactMap { $0 }, start: entry.year,
                              picture: entry.availablePhoto(in: archive)?.file)
    }
}

nonisolated struct ResearchHit: Identifiable {
    let record: ResearchRecord
    let score: Int
    var id: String { record.id }
}

nonisolated struct ResearchResults {
    let terms: ResearchTerms
    let hits: [ResearchHit]
    let counts: [ResearchCategory: Int]

    // Return counts before applying the category so the user can switch between
    // sections without losing sight of other matches.
    @concurrent static func search(_ records: [ResearchRecord], query: ResearchQuery,
                                   bookmarks: Set<String>) async throws -> Self {
        let terms = ResearchTerms(query.text)
        var hits = [ResearchHit]()
        var counts: [ResearchCategory: Int] = [:]
        for record in records {
            try Task.checkCancellation()
            guard query.allows(record, bookmarks: bookmarks),
                  let score = terms.score(record, any: query.matchAny) else { continue }
            counts[record.category, default: 0] += 1
            if query.category == nil || query.category == record.category {
                hits.append(ResearchHit(record: record, score: score))
            }
        }
        hits.sort(by: query.order.precedes)
        return ResearchResults(terms: terms, hits: hits, counts: counts)
    }

    func count(_ category: ResearchCategory?) -> Int {
        if let category { return counts[category] ?? 0 }
        return counts.values.reduce(0, +)
    }

    func relatedSites(in archive: [LotSite]) -> [LotSite] {
        let ids = Set(hits.flatMap(\.record.siteIDs))
        return archive.filter { ids.contains($0.id) }
    }

    func export() -> String {
        let sections = hits.map { $0.record.readingCopy() }
        return (["Afterlot · \(hits.count) results"] + sections).joined(separator: "\n\n")
    }
}
