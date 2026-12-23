import Foundation

nonisolated struct DeskStatus: Decodable {
    let status: String
    let edition: String
    let generatedAt: String
    let schema: Int
    let revision: Int
    let checksum: String
}

nonisolated struct DeskCard: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let city: String
    let state: String
    let kind: String
    let status: String
    let opened: Int
    let closed: Int
    let span: Int
    let photoCount: Int
    let eventCount: Int
    let latitude: Double
    let longitude: Double
}

nonisolated struct DeskFeatured: Decodable, Identifiable {
    let siteId: String
    let reason: String
    let weight: Int
    let site: DeskCard
    var id: String { siteId }
}

nonisolated struct DeskBriefing: Decodable {
    let date: String
    let site: DeskCard
    let prompt: String
    let dispatchId: String
    let headline: String
    var focus: String?
    var caution: String?
}

nonisolated struct DeskDispatch: Decodable, Identifiable, Hashable {
    let id: String
    let siteId: String
    let title: String
    let dek: String
    let body: String
    let tone: String
    let published: String
}

nonisolated struct DeskStats: Decodable {
    let sites: Int
    let events: Int
    let photos: Int
    let dispatches: Int
    let oldestOpening: Int
    let latestClosure: Int
    var collections: Int?
}

nonisolated struct DeskGlossaryItem: Decodable, Identifiable, Hashable {
    let term: String
    let meaning: String
    var id: String { term }
}

nonisolated struct DeskRouteStop: Decodable, Hashable {
    let siteId: String
    let prompt: String
}

nonisolated struct DeskRoute: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let siteIds: [String]
    let stops: [DeskRouteStop]
}

nonisolated struct DeskChecklistItem: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    var done: Bool?
}

nonisolated struct DeskQuizItem: Decodable, Identifiable, Hashable {
    let id: String
    let siteId: String
    let prompt: String
    let choices: [Int]
}

nonisolated struct DeskQuizGrade: Decodable {
    let total: Int
    let score: Int
}

nonisolated struct DeskNotePreview: Decodable {
    let characters: Int
    let words: Int
    let preview: String
}

nonisolated struct DeskBrief: Decodable {
    let siteId: String
    let focus: String
    let caution: String
    let lookFor: [String]
    let questions: [String]
}

nonisolated struct DeskSurvey: Decodable {
    let siteId: String
    let condition: String
    let access: String
    let risk: String
}

nonisolated struct DeskRelated: Decodable {
    let dispatches: [DeskDispatch]
    let peers: [DeskCard]
    var brief: DeskBrief?
    var survey: DeskSurvey?
    var nearby: [DeskNearbyHit]?
    var tags: [String]?
}

nonisolated struct DeskTimelineEvent: Decodable, Identifiable, Hashable {
    let siteId: String
    let siteName: String
    let year: Int
    let title: String
    let detail: String
    var id: String { "\(siteId)-\(year)-\(title)" }
}

nonisolated struct DeskRegion: Decodable, Identifiable, Hashable {
    let state: String
    let count: Int
    let cities: [String]
    let sites: [DeskCard]
    var id: String { state }
}

nonisolated struct DeskKindGroup: Decodable, Identifiable, Hashable {
    let kind: String
    let count: Int
    let siteIds: [String]
    var id: String { kind }
}

nonisolated struct DeskCollection: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let siteIds: [String]
    var sites: [DeskCard]?
}

nonisolated struct DeskAlert: Decodable, Identifiable, Hashable {
    let id: String
    let level: String
    let title: String
    let detail: String
}

nonisolated struct DeskMethod: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
}

nonisolated struct DeskChangelog: Decodable, Identifiable, Hashable {
    let edition: String
    let date: String
    let notes: String
    var id: String { edition }
}

nonisolated struct DeskPrompt: Decodable, Identifiable, Hashable {
    let id: String
    let tag: String
    let text: String
}

nonisolated struct DeskTag: Decodable, Identifiable, Hashable {
    let id: String
    let label: String
    let siteIds: [String]
}

nonisolated struct DeskReading: Decodable, Identifiable, Hashable {
    let id: String
    let siteId: String
    let title: String
    let url: String
}

nonisolated struct DeskNearbyHit: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let city: String
    let state: String
    let kind: String
    let km: Double
}

nonisolated struct DeskDigest: Decodable {
    let date: String
    let briefing: DeskBriefing
    let featured: [DeskFeatured]
    let alerts: [DeskAlert]
    let prompt: DeskPrompt
    let method: DeskMethod
    let random: DeskCard
}

nonisolated struct DeskWatchItem: Codable, Identifiable, Hashable {
    let id: String
    let siteId: String
    let reason: String
    var site: DeskCard?
}

nonisolated struct DeskReport: Codable, Identifiable, Hashable {
    let id: String
    let siteId: String
    let status: String
    let note: String
}

nonisolated struct DeskItineraryStop: Decodable, Hashable {
    let siteId: String
    let name: String
    let city: String
    let prompt: String
    let kmFromPrevious: Double
}

nonisolated struct DeskItinerary: Decodable {
    let siteIds: [String]
    let stops: [DeskItineraryStop]
    let km: Double
}

nonisolated struct DeskCompare: Decodable {
    let left: DeskCard
    let right: DeskCard
    let sharedKind: Bool
    let yearGap: Int
    let spanDelta: Int
    var km: Double?
    var notes: [String]?
}

nonisolated struct DeskLayers: Decodable, Equatable {
    let siteId: String
    let street: [DeskPhoto]
    let aerial: [DeskPhoto]
    let satellite: [DeskPhoto]
}

nonisolated struct DeskPhoto: Decodable, Hashable {
    let file: String
    let year: Int
    let caption: String
}

nonisolated struct DeskGraph: Decodable {
    let nodes: [DeskGraphNode]
    let edges: [DeskGraphEdge]
}

nonisolated struct DeskGraphNode: Decodable, Identifiable, Hashable {
    let id: String
    let name: String
    let kind: String
    let state: String
}

nonisolated struct DeskGraphEdge: Decodable, Hashable {
    let from: String
    let to: String
    let reason: String
}

nonisolated enum LotDeskOrigin {
    static let production = "https://explorer.deadmallexplorer.app"

    static var current: String {
        if ProcessInfo.processInfo.arguments.contains("-deskOffline") { return "" }
        if let configured = Bundle.main.object(forInfoDictionaryKey: "ArchiveDeskURL") as? String {
            let trimmed = configured.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { return trimmed }
        }
        return production
    }
}

/// Only complete, compatible editions can supply data to the desk.
/// Personal sites and their photographs never appear in these DTOs.
nonisolated struct DeskSnapshot: Decodable, Sendable {
    let schema: Int
    let revision: Int
    let edition: String
    let generatedAt: String
    let featured: [DeskFeatured]
    let dispatches: [DeskDispatch]
    let stats: DeskStats
    let glossary: [DeskGlossaryItem]
    let routes: [DeskRoute]
    let checklist: [DeskChecklistItem]
    let quiz: [DeskQuizItem]
    let catalog: [DeskCard]
    let timeline: [DeskTimelineEvent]
    let regions: [DeskRegion]
    let kinds: [DeskKindGroup]
    let collections: [DeskCollection]
    let alerts: [DeskAlert]
    let methods: [DeskMethod]
    let changelog: [DeskChangelog]
    let prompts: [DeskPrompt]
    let tags: [DeskTag]
    let reading: [DeskReading]
    let graph: DeskGraph
    let related: [String: DeskRelated]
    let layers: [String: DeskLayers]

    func validate(against seed: Self? = nil) throws {
        let ids = Set(catalog.map(\.id))
        guard schema == 1, revision > 0, !ids.isEmpty, ids.count == catalog.count,
              ids == Set(related.keys), ids == Set(layers.keys), stats.sites == ids.count,
              !methods.isEmpty, !prompts.isEmpty, !dispatches.isEmpty, !quiz.isEmpty,
              Set(quiz.map(\.id)).count == quiz.count, Set(checklist.map(\.id)).count == checklist.count,
              catalog.allSatisfy({ site in
                  (1...9999).contains(site.opened) && (site.opened...9999).contains(site.closed)
                      && site.closed - site.opened == site.span
                      && (-90...90).contains(site.latitude) && (-180...180).contains(site.longitude)
              }),
              routes.allSatisfy({ route in
                  route.stops.map(\.siteId) == route.siteIds &&
                  (2...9).contains(route.siteIds.count) &&
                  Set(route.siteIds).count == route.siteIds.count && ids.isSuperset(of: route.siteIds)
              }),
              quiz.allSatisfy({ item in
                  guard let site = card(item.siteId) else { return false }
                  return Set(item.choices).count == item.choices.count && item.choices.contains(site.closed)
              }),
              featured.allSatisfy({ card($0.siteId) == $0.site }),
              dispatches.allSatisfy({ ids.contains($0.siteId) }),
              collections.allSatisfy({ ids.isSuperset(of: $0.siteIds) }),
              timeline.allSatisfy({ ids.contains($0.siteId) }),
              reading.allSatisfy({ ids.contains($0.siteId) && URL(string: $0.url)?.scheme == "https" })
        else { throw LotDeskFault.incompatible }
        // Public site identifiers, URLs and photo references ship with the binary.
        if let seed {
            guard catalog == seed.catalog, revision >= seed.revision, seed.reading == reading,
                  layers == seed.layers else {
                throw LotDeskFault.incompatible
            }
        }
    }

    func card(_ id: String) -> DeskCard? { catalog.first { $0.id == id } }

    func digest(at date: Date) -> DeskDigest {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? calendar.timeZone
        let day = calendar.ordinality(of: .day, in: .year, for: date) ?? 1
        let site = catalog[day % catalog.count]
        let dispatch = dispatches.first { $0.siteId == site.id } ?? dispatches[0]
        let brief = related[site.id]?.brief
        let stamp = String(date.ISO8601Format().prefix(10))
        let briefing = DeskBriefing(date: stamp, site: site, prompt: dispatch.body, dispatchId: dispatch.id,
                                    headline: "Today in the archive: \(site.name)", focus: brief?.focus ?? dispatch.dek,
                                    caution: brief?.caution)
        return DeskDigest(date: stamp, briefing: briefing, featured: Array(featured.prefix(3)), alerts: alerts,
                          prompt: prompts[day % prompts.count], method: methods[day % methods.count], random: site)
    }

    func compare(_ left: String, _ right: String) -> DeskCompare? {
        guard left != right, let a = card(left), let b = card(right) else { return nil }
        return DeskCompare(left: a, right: b, sharedKind: a.kind == b.kind, yearGap: abs(a.closed - b.closed),
                           spanDelta: abs(a.span - b.span), km: a.distance(to: b),
                           notes: [a.status == b.status ? "Both sites are \(a.status.lowercased())."
                                   : "\(a.name) is \(a.status.lowercased()). \(b.name) is \(b.status.lowercased())."])
    }

    /// Keep the first stop. Round each great-circle leg before selecting the nearest
    /// remaining stop so equal distances keep input order on both platforms.
    func itinerary(_ ids: [String]) throws -> DeskItinerary {
        var remaining = ids.compactMap(card)
        guard (2...9).contains(ids.count), Set(ids).count == ids.count, remaining.count == ids.count
        else { throw LotDeskFault.invalidPlan }
        var previous: DeskCard?
        var stops: [DeskItineraryStop] = []
        while !remaining.isEmpty {
            let index = remaining.indices.min { i, j in
                (previous?.distance(to: remaining[i]) ?? 0) < (previous?.distance(to: remaining[j]) ?? 0)
            } ?? 0
            let site = remaining.remove(at: index)
            stops.append(DeskItineraryStop(siteId: site.id, name: site.name, city: site.city,
                                           prompt: related[site.id]?.brief?.focus ?? site.name,
                                           kmFromPrevious: previous?.distance(to: site) ?? 0))
            previous = site
        }
        let total = stops.reduce(0) { $0 + $1.kmFromPrevious }
        return DeskItinerary(siteIds: stops.map(\.siteId), stops: stops, km: (total * 10).rounded() / 10)
    }
}

nonisolated extension DeskCard {
    func distance(to other: DeskCard) -> Double {
        let rad = Double.pi / 180
        let dLat = (other.latitude - latitude) * rad
        let dLon = (other.longitude - longitude) * rad
        let a = pow(sin(dLat / 2), 2) + cos(latitude * rad) * cos(other.latitude * rad) * pow(sin(dLon / 2), 2)
        return (6371 * 2 * atan2(sqrt(a), sqrt(max(0, 1 - a))) * 10).rounded() / 10
    }
}
