import Foundation
import Network

/// A desk session pins one immutable edition. Only a later launch reads a staged update.
/// Checklist marks, watchlist entries and local field reports are stored independently.
@MainActor @Observable final class LotDeskStore {
    private static let editionKey = "lot.desk.edition.v1"
    private static let progressKey = "lot.desk.progress.v1"
    private static let legacyChecklistKey = "lot.desk.checklist"
    private let client: LotDeskClient
    private let defaults: UserDefaults
    private var progress = Progress()
    private var seed: DeskSnapshot?
    private var checksum = ""
    private var stagedRevision: Int?
    private var requestID = UUID()
    private var routeID = UUID()
    @ObservationIgnored private var monitor: NWPathMonitor?
    @ObservationIgnored private var wasOffline = false

    private(set) var snapshot: DeskSnapshot?
    private(set) var digest: DeskDigest?
    private(set) var searchHits: [DeskCard] = []
    private(set) var searched = false
    private(set) var quizScore: DeskQuizGrade?
    private(set) var notePreview: DeskNotePreview?
    private(set) var comparison: DeskCompare?
    private(set) var trip: DeskItinerary?
    private(set) var routeMessage: String?
    private(set) var loading = false
    private(set) var reachable = false
    private(set) var fault: String?
    private(set) var localWarning: String?

    private struct Progress: Codable {
        let schema: Int
        var watched: [DeskWatchItem]
        var checks: Set<String>
        var reports: [DeskReport]

        init() {
            schema = 1
            watched = []
            checks = []
            reports = []
        }
    }

    var hasUpdate: Bool { stagedRevision != nil }
    var canSync: Bool { !client.origin.isEmpty }
    var catalog: [DeskCard] { snapshot?.catalog ?? [] }
    var briefing: DeskBriefing? { digest?.briefing }
    var featured: [DeskFeatured] { snapshot?.featured ?? [] }
    var timeline: [DeskTimelineEvent] { snapshot?.timeline ?? [] }
    var related: [String: DeskRelated] { snapshot?.related ?? [:] }
    var layers: [String: DeskLayers] { snapshot?.layers ?? [:] }
    var nearby: [String: [DeskNearbyHit]] { related.compactMapValues(\.nearby) }
    var watchlist: [DeskWatchItem] { progress.watched }
    var reports: [DeskReport] { progress.reports }
    var checklist: [DeskChecklistItem] {
        (snapshot?.checklist ?? []).map { item in
            var value = item
            value.done = progress.checks.contains(item.id)
            return value
        }
    }

    init(defaults: UserDefaults = .standard, client: LotDeskClient = LotDeskClient()) {
        self.defaults = defaults
        self.client = client
        guard let data = defaults.data(forKey: Self.progressKey) else {
            if let old = defaults.data(forKey: Self.legacyChecklistKey) {
                guard let checklist = try? JSONDecoder().decode([DeskChecklistItem].self, from: old) else {
                    localWarning = "The original checklist could not be opened. It has been preserved."
                    return
                }
                var migrated = Progress()
                migrated.checks = Set(checklist.filter { $0.done == true }.map(\.id))
                persist(migrated)
                if localWarning == nil { defaults.removeObject(forKey: Self.legacyChecklistKey) }
            }
            return
        }
        if let saved = try? JSONDecoder().decode(Progress.self, from: data), saved.schema == 1 {
            progress = saved
        } else {
            localWarning = "Saved desk entries could not be opened. They have been preserved. Reset local data to start over."
        }
    }

    deinit { monitor?.cancel() }

    func reset() {
        requestID = UUID()
        routeID = UUID()
        loading = false
        reachable = false
        for key in [Self.editionKey, Self.progressKey, Self.legacyChecklistKey] { defaults.removeObject(forKey: key) }
        progress = Progress()
        searchHits = []
        searched = false
        comparison = nil
        trip = nil
        quizScore = nil
        routeMessage = nil
        notePreview = nil
        localWarning = nil
        fault = nil
        stagedRevision = nil
        checksum = ""
        seed = nil
        snapshot = nil
        digest = nil
        Task { await refresh() }
    }

    private func persist(_ edited: Progress) {
        guard localWarning == nil else { return }
        do {
            let encoded = try JSONEncoder().encode(edited)
            defaults.set(encoded, forKey: Self.progressKey)
            guard defaults.data(forKey: Self.progressKey) == encoded else { throw CocoaError(.fileWriteUnknown) }
            progress = edited
        } catch {
            localWarning = "The desk change could not be saved. Check free space and reopen the app."
        }
    }

    private func monitorNetwork() {
        guard monitor == nil else { return }
        let paths = NWPathMonitor()
        paths.pathUpdateHandler = { [weak self] path in
            let connected = path.status == .satisfied
            Task { @MainActor in
                guard let self else { return }
                let shouldRefresh = self.wasOffline && connected
                self.wasOffline = !connected
                if !connected { self.reachable = false }
                if shouldRefresh { await self.refresh() }
            }
        }
        paths.start(queue: DispatchQueue(label: "Afterlot.ArchiveDesk.Network"))
        monitor = paths
    }

    /// A checksum failure discards only the public cache. Private progress remains intact.
    private func loadLocal(token: UUID) async throws {
        let cache = defaults.data(forKey: Self.editionKey)
        let (bundled, revision, digest, validCache) = try await Task.detached {
            let source = try DeskEdition.bundled()
            let seed = try source.snapshot()
            if let cache, let saved = try? JSONDecoder().decode(DeskEdition.self, from: cache),
               let verified = try? DeskEdition(bytes: saved.bytes, expected: saved.checksum),
               let updated = try? verified.snapshot(seed: seed), updated.revision > seed.revision {
                return (seed, updated, verified.checksum, true)
            }
            return (seed, seed, source.checksum, false)
        }.value
        guard token == requestID else { throw CancellationError() }
        if !validCache && cache != nil { defaults.removeObject(forKey: Self.editionKey) }
        self.seed = bundled
        self.snapshot = revision
        self.checksum = digest
        self.digest = revision.digest(at: Date())
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        let token = UUID()
        requestID = token
        fault = nil
        defer { if token == requestID { loading = false } }
        do {
            if snapshot == nil { try await loadLocal(token: token) }
            guard canSync, let seed, let snapshot else { return }
            monitorNetwork()
            let status = try await client.status()
            guard token == requestID else { return }
            let revision = stagedRevision ?? snapshot.revision
            guard status.revision >= revision,
                  status.revision > revision || status.checksum == checksum
            else { throw LotDeskFault.incompatible }
            let edition = try await client.update(info: status, current: checksum, seed: seed)
            try Task.checkCancellation()
            guard token == requestID else { return }
            if let edition, status.revision > revision {
                defaults.set(try JSONEncoder().encode(edition), forKey: Self.editionKey)
                stagedRevision = status.revision
                checksum = edition.checksum
            }
            reachable = true
        } catch {
            guard token == requestID, !Task.isCancelled else { return }
            reachable = false
            if snapshot == nil {
                fault = "The local desk could not be opened. Your site archive is still available."
            } else if error is LotDeskFault || error is DecodingError {
                fault = "The server edition could not be verified. Your current edition is unchanged."
            } else {
                fault = "The server is unavailable. You can keep working offline."
            }
        }
    }

    func search(_ query: String, kind: String? = nil) {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searched = !term.isEmpty || kind != nil
        searchHits = catalog.filter { site in
            if let kind, kind != site.kind { return false }
            if term.isEmpty { return kind != nil }
            return [site.name, site.city, site.kind, site.status, site.state]
                .contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }

    func preview(note: String) async {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        notePreview = DeskNotePreview(characters: text.count, words: text.split(whereSeparator: \.isWhitespace).count,
                                     preview: String(text.prefix(160)))
    }

    func toggleWatch(siteId: String, reason: String) async {
        guard let site = snapshot?.card(siteId) else { return }
        var edited = progress
        if watching(siteId) {
            edited.watched.removeAll { $0.siteId == siteId }
        } else {
            edited.watched.append(DeskWatchItem(id: siteId, siteId: siteId, reason: reason, site: site))
        }
        persist(edited)
    }

    func watching(_ siteId: String) -> Bool {
        progress.watched.contains { $0.siteId == siteId }
    }

    func sendReport(siteId: String, status: String, note: String) async {
        guard snapshot?.card(siteId) != nil, note.count <= 1000 else { return }
        var edited = progress
        let report = DeskReport(id: UUID().uuidString, siteId: siteId, status: status, note: note)
        guard !edited.reports.contains(where: {
            $0.siteId == siteId && $0.status == status && $0.note == note
        }) else { return }
        edited.reports.append(report)
        persist(edited)
    }

    func removeReport(_ id: String) {
        var edited = progress
        edited.reports.removeAll { $0.id == id }
        persist(edited)
    }

    func grade(answers: [String: Int]) {
        guard let snapshot else { return }
        let questions = snapshot.quiz.prefix(4)
        let correct = questions.filter { answers[$0.id] == snapshot.card($0.siteId)?.closed }
        quizScore = DeskQuizGrade(total: questions.count, score: correct.count)
    }

    func compare(left: String, right: String) {
        comparison = snapshot?.compare(left, right)
    }

    func planTrip(siteIds: [String]) async {
        let token = UUID()
        routeID = token
        guard let snapshot, let plan = try? snapshot.itinerary(siteIds) else {
            trip = nil
            routeMessage = "Choose two to nine different archive sites."
            return
        }
        trip = plan
        routeMessage = "Calculated on this device."
        guard canSync else { return }
        do {
            try await client.verify(siteIds, using: snapshot)
            guard token == routeID else { return }
            routeMessage = "Server and device agree on the route and distance."
        } catch {
            guard token == routeID, !Task.isCancelled else { return }
            routeMessage = error is LotDeskFault
                ? "The server returned a different result. Showing the device calculation."
                : "Server unavailable. Showing the device calculation."
        }
    }

    func toggleCheck(_ item: DeskChecklistItem) {
        guard snapshot?.checklist.contains(where: { $0.id == item.id }) == true else { return }
        var edited = progress
        if !edited.checks.insert(item.id).inserted { edited.checks.remove(item.id) }
        persist(edited)
    }

    func dispatches(for siteId: String) -> [DeskDispatch] {
        related[siteId]?.dispatches ?? []
    }
}
