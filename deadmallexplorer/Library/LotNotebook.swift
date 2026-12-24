import SwiftUI

struct LotMemo: Identifiable, Codable, Hashable {
    let id: UUID
    let siteID: String
    var text: String
    var tag: String
    var modified: Date
    var photo: String?

    func matches(_ words: [String], archive: LotArchive) -> Bool {
        let title = archive.site(siteID)?.name ?? ""
        return [text, tag, title].joined(separator: " ").containsWords(words)
    }
    func export(in archive: LotArchive) -> String {
        let site = archive.site(siteID)
        let frame = site?.withDrawings().first { $0.file == photo }
        return [site?.name, modified.formatted(), tag, text, frame?.fullCredit()]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

struct LotFolder: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var symbol: String
    var ids: [String]
    func includes(_ site: String) -> Bool { ids.contains(site) }
}

private struct ShelfState: Codable {
    var saved: [String] = []
    var recent: [String] = []
    var notes: [LotMemo] = []
    var folders: [LotFolder] = []
    var frames: [String] = []
    // Optional fields keep pre-tools shelves readable.
    var practice: PracticeProgress?
    var searches: [SavedResearchQuery]?
}

@Observable final class LotNotebook {
    private static let key = "lot.shelf.v1"
    private static let historyKey = "lot.recent.v1"
    private let vault: ResearchVault
    private let defaults: UserDefaults
    private var shelf: ShelfState
    private(set) var keepsHistory: Bool
    private(set) var recent: [String]
    private(set) var savedIDs: Set<String>
    private(set) var frameIDs: Set<String>
    var notes: [LotMemo] { shelf.notes }
    var folders: [LotFolder] { shelf.folders }
    var saved: [String] { shelf.saved }
    var frames: [String] { shelf.frames }
    var practice: PracticeProgress { shelf.practice ?? PracticeProgress() }
    var searches: [SavedResearchQuery] { shelf.searches ?? [] }

    init(vault: ResearchVault = LotDefaults.vault, defaults: UserDefaults = LotDefaults.store) {
        self.vault = vault
        self.defaults = defaults
        keepsHistory = defaults.object(forKey: "lot.history") as? Bool ?? true
        let state = LotDefaults.read(ShelfState.self, Self.key, vault: vault, store: defaults) ?? ShelfState()
        shelf = state
        recent = LotDefaults.read([String].self, Self.historyKey, vault: vault, store: defaults) ?? state.recent
        savedIDs = Set(state.saved)
        frameIDs = Set(state.frames)
        if !state.recent.isEmpty { saveHistory(recent) }
    }

    /// Keep a failed edit in the presenting editor. Every other screen observes
    /// the last committed version, including the indexes used by archive filters.
    @discardableResult
    private func edit(_ change: (inout ShelfState) -> Void) -> Bool {
        var next = shelf
        change(&next)
        guard LotDefaults.write(next, Self.key, vault: vault, store: defaults) else { return false }
        if next.saved != shelf.saved { savedIDs = Set(next.saved) }
        if next.frames != shelf.frames { frameIDs = Set(next.frames) }
        shelf = next
        return true
    }

    @discardableResult
    private func saveHistory(_ proposal: [String]) -> Bool {
        guard LotDefaults.write(proposal, Self.historyKey, vault: vault, store: defaults) else { return false }
        recent = proposal
        // Early shelves carried the history inline. Keep that field through
        // unrelated changes until writing the dedicated history file succeeds.
        if !shelf.recent.isEmpty {
            guard edit({ $0.recent = [] }) else { return false }
            vault.refreshBackup(Self.key)
        }
        if proposal.isEmpty { vault.refreshBackup(Self.historyKey) }
        return true
    }

    func has(_ id: String) -> Bool { savedIDs.contains(id) }
    func hasFrame(_ file: String) -> Bool { frameIDs.contains(file) }

    @discardableResult
    func finishPractice(_ round: PracticeRound, at date: Date = Date()) -> Bool {
        guard round.current() == nil, !round.responses.isEmpty else { return false }
        var progress = practice
        progress.record(round, at: date)
        return edit { $0.practice = progress }
    }

    func clearPractice() {
        if edit({ $0.practice = nil }) { vault.refreshBackup(Self.key) }
    }

    @discardableResult
    func saveSearch(_ search: SavedResearchQuery) -> Bool {
        guard !search.name.trimmed().isEmpty, !searches.contains(where: {
            $0.id != search.id && $0.name.localizedCaseInsensitiveCompare(search.name.trimmed()) == .orderedSame
        }) else { return false }
        return edit {
            $0.searches = [search] + searches.filter { $0.id != search.id }
        }
    }

    func removeSearch(_ id: UUID) {
        if edit({ $0.searches?.removeAll { $0.id == id } }) { vault.refreshBackup(Self.key) }
    }

    func toggle(_ id: String) {
        edit {
            if has(id) { $0.saved.removeAll { $0 == id } }
            else { $0.saved.insert(id, at: 0) }
        }
    }

    func toggleFrame(_ file: String) {
        edit {
            if hasFrame(file) { $0.frames.removeAll { $0 == file } }
            else { $0.frames.insert(file, at: 0) }
        }
    }

    @discardableResult
    func saveFrames(_ files: [String]) -> Bool {
        var known = frameIDs
        let fresh = files.filter { !$0.isEmpty && known.insert($0).inserted }
        guard !fresh.isEmpty else { return true }
        return edit { $0.frames.insert(contentsOf: fresh, at: 0) }
    }

    func visit(_ id: String) {
        guard keepsHistory, recent.first != id else { return }
        saveHistory([id] + Array(recent.filter { $0 != id }.prefix(39)))
    }

    func setHistory(_ enabled: Bool) {
        guard enabled || saveHistory([]) else { return }
        keepsHistory = enabled
        defaults.set(enabled, forKey: "lot.history")
    }

    func clearRecent() { saveHistory([]) }
    func notes(for site: String) -> [LotMemo] { notes.filter { $0.siteID == site } }

    @discardableResult
    func store(_ note: LotMemo) -> Bool {
        edit { next in
            next.notes.removeAll { $0.id == note.id }
            next.notes.insert(note, at: 0)
        }
    }

    func removeNote(_ id: UUID) {
        edit { $0.notes.removeAll { $0.id == id } }
    }

    func folder(_ id: UUID) -> LotFolder? { folders.first { $0.id == id } }

    func uniqueName(_ text: String, excluding id: UUID) -> Bool {
        let name = text.trimmed()
        return !name.isEmpty && !folders.contains {
            $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    @discardableResult
    func storeFolder(_ folder: LotFolder) -> Bool {
        edit { next in
            if let index = next.folders.firstIndex(where: { $0.id == folder.id }) { next.folders[index] = folder }
            else { next.folders.insert(folder, at: 0) }
        }
    }

    func toggleEntry(_ siteID: String, folderID: UUID) {
        guard var value = folder(folderID) else { return }
        if value.includes(siteID) { value.ids.removeAll { $0 == siteID } }
        else { value.ids.insert(siteID, at: 0) }
        storeFolder(value)
    }

    @discardableResult
    func removeFolder(_ id: UUID) -> Bool {
        edit { $0.folders.removeAll { $0.id == id } }
    }

    func forget(_ site: LotSite) {
        saveHistory(recent.filter { $0 != site.id })
        let removed = Set(site.photos.map(\.file))
        if edit({ next in
            next.notes.removeAll { $0.siteID == site.id }
            next.practice?.removeSite(site.id)
            next.searches?.removeAll { $0.query.siteID == site.id }
            next.saved.removeAll { $0 == site.id }
            for i in next.folders.indices { next.folders[i].ids.removeAll { $0 == site.id } }
            next.detach(removed)
        }) { vault.refreshBackup(Self.key) }
    }

    func forgetPhotos(_ files: Set<String>) {
        if edit({ $0.detach(files) }) { vault.refreshBackup(Self.key) }
    }

    func reset() {
        if LotDefaults.remove(Self.key, vault: vault, store: defaults) {
            shelf = ShelfState()
            savedIDs = []
            frameIDs = []
        }
        if LotDefaults.remove(Self.historyKey, vault: vault, store: defaults) {
            recent = []
            setHistory(true)
        }
    }
}

private extension ShelfState {
    mutating func detach(_ files: Set<String>) {
        practice?.removePhotos(files)
        frames.removeAll(where: files.contains)
        for i in notes.indices where files.contains(notes[i].photo ?? "") {
            notes[i].photo = nil
        }
    }
}
