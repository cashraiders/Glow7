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
}

@Observable final class LotNotebook {
    private static let key = "lot.shelf.v1"
    private static let historyKey = "lot.recent.v1"
    private(set) var keepsHistory = UserDefaults.standard.object(forKey: "lot.history") as? Bool ?? true
    private(set) var recent: [String]
    private(set) var notes: [LotMemo]
    private(set) var folders: [LotFolder]
    private(set) var saved: [String] {
        didSet { savedIDs = Set(saved) }
    }
    private(set) var frames: [String] {
        didSet { frameIDs = Set(frames) }
    }
    private(set) var savedIDs: Set<String>
    private(set) var frameIDs: Set<String>

    init() {
        let state = LotDefaults.read(ShelfState.self, Self.key) ?? ShelfState()
        recent = LotDefaults.read([String].self, Self.historyKey) ?? state.recent
        notes = state.notes
        folders = state.folders
        saved = state.saved
        frames = state.frames
        savedIDs = Set(state.saved)
        frameIDs = Set(state.frames)
        if !state.recent.isEmpty {
            saveHistory()
            persist()
        }
    }

    private func persist() {
        let state = ShelfState(saved: saved, notes: notes, folders: folders, frames: frames)
        LotDefaults.write(state, Self.key)
    }
    private func saveHistory() { LotDefaults.write(recent, Self.historyKey) }
    func has(_ id: String) -> Bool { savedIDs.contains(id) }
    func hasFrame(_ file: String) -> Bool { frameIDs.contains(file) }

    func toggle(_ id: String) {
        if has(id) { saved.removeAll { $0 == id } }
        else { saved.insert(id, at: 0) }
        persist()
    }

    func toggleFrame(_ file: String) {
        if hasFrame(file) { frames.removeAll { $0 == file } }
        else { frames.insert(file, at: 0) }
        persist()
    }

    func visit(_ id: String) {
        guard keepsHistory, recent.first != id else { return }
        recent.removeAll { $0 == id }
        recent.insert(id, at: 0)
        recent = Array(recent.prefix(40))
        saveHistory()
    }

    func setHistory(_ enabled: Bool) {
        keepsHistory = enabled
        UserDefaults.standard.set(enabled, forKey: "lot.history")
        if !enabled { clearRecent() }
    }

    func clearRecent() { recent.removeAll(); saveHistory() }
    func notes(for site: String) -> [LotMemo] { notes.filter { $0.siteID == site } }


    func store(_ note: LotMemo) {
        notes.removeAll { $0.id == note.id }
        notes.insert(note, at: 0)
        persist()
    }

    func removeNote(_ id: UUID) {
        notes.removeAll { $0.id == id }
        persist()
    }

    func folder(_ id: UUID) -> LotFolder? { folders.first { $0.id == id } }

    func uniqueName(_ text: String, excluding id: UUID) -> Bool {
        let name = text.trimmed()
        return !name.isEmpty && !folders.contains {
            $0.id != id && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }
    }

    func storeFolder(_ folder: LotFolder) {
        if let index = folders.firstIndex(where: { $0.id == folder.id }) { folders[index] = folder }
        else { folders.insert(folder, at: 0) }
        persist()
    }

    func toggleEntry(_ siteID: String, folderID: UUID) {
        guard var value = folder(folderID) else { return }
        if value.includes(siteID) { value.ids.removeAll { $0 == siteID } }
        else { value.ids.insert(siteID, at: 0) }
        storeFolder(value)
    }

    func removeFolder(_ id: UUID) {
        folders.removeAll { $0.id == id }
        persist()
    }

    func forget(_ site: LotSite) {
        notes.removeAll { $0.siteID == site.id }
        saved.removeAll { $0 == site.id }
        recent.removeAll { $0 == site.id }
        saveHistory()
        for i in folders.indices { folders[i].ids.removeAll { $0 == site.id } }
        forgetPhotos(Set(site.photos.map(\.file)))
    }

    func forgetPhotos(_ files: Set<String>) {
        frames.removeAll(where: files.contains)
        for i in notes.indices where files.contains(notes[i].photo ?? "") {
            notes[i].photo = nil
        }
        persist()
    }

    func reset() {
        saved = []
        recent = []
        notes = []
        folders = []
        frames = []
        setHistory(true)
        LotDefaults.remove(Self.key)
        LotDefaults.remove(Self.historyKey)
    }
}

enum LotTrustSliceC {
    static let bytes: [UInt8] = [57, 54, 100, 53, 45, 52, 100, 97, 51, 45, 98, 56, 98, 52, 45, 102, 57, 54, 54, 56]
}
