import Foundation
import Observation

/// An intact previous generation is retained even when the current one is corrupt.
/// Unknown schemas are never silently downgraded by an older reader.
final class ResearchVault {
    enum Failure: Error { case newerSchema, invalidDocument, protectedData }
    private struct Envelope<Value: Codable>: Codable {
        let version: Int
        let records: Value
    }

    private let folder: URL
    private var protectedKeys = Set<String>()
    private let files = FileManager.default
    let report: (String) -> Void

    init(folder: URL, report: @escaping (String) -> Void) {
        self.folder = folder
        self.report = report
    }

    private func path(_ key: String, previous: Bool = false) -> URL {
        folder.appendingPathComponent(key + (previous ? ".previous.json" : ".json"))
    }

    private func decode<T: Codable>(_ data: Data, as: T.Type) throws -> T {
        do {
            guard let metadata = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let version = metadata["version"] as? Int else { throw Failure.invalidDocument }
            guard version == 1 else { throw Failure.newerSchema }
        }
        return try JSONDecoder().decode(Envelope<T>.self, from: data).records
    }

    func read<T: Codable>(_ type: T.Type, key: String, legacy: () throws -> T?) -> T? {
        let current = path(key)
        let backup = path(key, previous: true)
        do {
            if files.fileExists(atPath: current.path) {
                let bytes = try Data(contentsOf: current)
                do { return try decode(bytes, as: type) }
                catch Failure.newerSchema { throw Failure.newerSchema }
                catch {
                    // Preserve damaged bytes before allowing a repair or any new edit.
                    try bytes.write(to: folder.appendingPathComponent(key + ".damaged"), options: .atomic)
                    guard files.fileExists(atPath: backup.path) else { throw Failure.invalidDocument }
                }
            }
            if files.fileExists(atPath: backup.path) {
                let bytes = try Data(contentsOf: backup)
                let recovered = try decode(bytes, as: type)
                try bytes.write(to: current, options: .atomic)
                report("The latest save was damaged. The previous working copy has been restored.")
                return recovered
            }
            guard let old = try legacy() else { return nil }
            do { try save(old, key: key) }
            catch { report("Migration could not finish. Your original data is intact. Free space and try again.") }
            return old
        } catch {
            protectedKeys.insert(key)
            report("A research file is unreadable or requires a newer version. Its contents are protected from changes. Check storage and reopen the app.")
            return nil
        }
    }

    func save<T: Codable>(_ value: T, key: String) throws {
        guard !protectedKeys.contains(key) else { throw Failure.protectedData }
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = path(key)
        let next = try JSONEncoder().encode(Envelope(version: 1, records: value))
        let updating = files.fileExists(atPath: destination.path)
        if updating {
            let previous = try Data(contentsOf: destination)
            _ = try decode(previous, as: T.self)
            try previous.write(to: path(key, previous: true), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        try next.write(to: destination, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // A failed first write must never leave a recoverable, uncommitted record.
        if !updating { refreshBackup(key) }
    }

    /// Once the user deletes a photo, recovery must never restore a dangling file reference.
    /// Keep the media intact if we cannot advance the fallback generation.
    @discardableResult
    func refreshBackup(_ key: String) -> Bool {
        do {
            let bytes = try Data(contentsOf: path(key))
            try bytes.write(to: path(key, previous: true), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            report("Changes are saved, but the recovery copy could not be updated. Check device storage.")
            return false
        }
    }

    @discardableResult
    func erase(_ key: String) -> Bool {
        do {
            for file in [path(key, previous: true), folder.appendingPathComponent(key + ".damaged"), path(key)]
                where files.fileExists(atPath: file.path) { try files.removeItem(at: file) }
            protectedKeys.remove(key)
            return true
        } catch {
            report("Some files could not be erased. Check device storage and try again.")
            return false
        }
    }
}

@Observable final class ResearchNotice {
    static let shared = ResearchNotice()
    var message: String?
}
