import Foundation

enum LotSampleData {
    private static let folderName = "Sample reading list"
    private static let trailTitle = "Sample research trail"
    private static let bookmarkIDs = ["central", "randall", "domino", "packard"]
    private static let recentIDs = ["central", "kings", "metrocenter", "northland", "randall"]

    @MainActor
    static func load(archive: LotArchive, book: LotNotebook, ledger: ChronicleLedger) {
        for site in personalSites() {
            archive.store(site)
        }
        for id in bookmarkIDs where archive.site(id) != nil && !book.has(id) {
            book.toggle(id)
        }
        installFolder(book)
        installNotes(book)
        for id in recentIDs where archive.site(id) != nil {
            book.visit(id)
        }
        if let frame = archive.site("central")?.photos.first, !book.hasFrame(frame.file) {
            book.toggleFrame(frame.file)
        }
        if let frame = archive.site("randall")?.photos.first, !book.hasFrame(frame.file) {
            book.toggleFrame(frame.file)
        }
        installTrail(archive: archive, ledger: ledger)
    }

    private static func personalSites() -> [LotSite] {
        [
            LotSite(
                id: "local-sample-arcade",
                name: "Harbor Arcade",
                city: "Buffalo",
                state: "NY",
                kind: .mall,
                status: .demolished,
                latitude: 42.8864,
                longitude: -78.8784,
                opened: 1978,
                closed: 2009,
                story: "A covered shopping arcade that emptied out after the downtown malls closed. The sample record lets you test editing, notes and timelines without touching the bundled archive.",
                sources: ["https://en.wikipedia.org/wiki/Buffalo,_New_York"],
                events: [
                    LotEvent(year: 1978, title: "Arcade opens", detail: "Local shops fill the glass-roofed arcade."),
                    LotEvent(year: 1996, title: "Anchor store leaves", detail: "Foot traffic drops after the largest tenant relocates."),
                    LotEvent(year: 2009, title: "Demolition", detail: "The structure is cleared for a surface lot.")
                ],
                photos: []
            ),
            LotSite(
                id: "local-sample-mill",
                name: "Riverbend Mill",
                city: "Providence",
                state: "RI",
                kind: .factory,
                status: .repurposed,
                latitude: 41.8240,
                longitude: -71.4128,
                opened: 1891,
                closed: 1984,
                story: "A brick textile mill later converted into studios. Use this sample site to check local-record flows, collections and research export.",
                sources: ["https://en.wikipedia.org/wiki/Providence,_Rhode_Island"],
                events: [
                    LotEvent(year: 1891, title: "Mill built", detail: "Spinning floors open along the river."),
                    LotEvent(year: 1984, title: "Production ends", detail: "The last loom stops; the building is mothballed."),
                    LotEvent(year: 2001, title: "Studios open", detail: "Adaptive reuse turns the mill into workspace.")
                ],
                photos: []
            )
        ]
    }

    @MainActor
    private static func installFolder(_ book: LotNotebook) {
        let existing = book.folders.first {
            $0.name.localizedCaseInsensitiveCompare(folderName) == .orderedSame
        }
        var folder = existing ?? LotFolder(id: UUID(), name: folderName, symbol: "books.vertical", ids: [])
        for id in bookmarkIDs where !folder.includes(id) {
            folder.ids.append(id)
        }
        for id in ["local-sample-arcade", "local-sample-mill"] where !folder.includes(id) {
            folder.ids.append(id)
        }
        book.storeFolder(folder)
    }

    @MainActor
    private static func installNotes(_ book: LotNotebook) {
        let samples: [(site: String, tag: String, text: String)] = [
            ("central", "Facade", "Compare the 2009 and 2025 street views — the empty windows vs the restored facade."),
            ("randall", "Parking", "The ring road and vast lots are clearer in aerial than in street photos."),
            ("local-sample-arcade", "Visit", "Sample note: check demolition year against city maps before publishing.")
        ]
        for item in samples {
            let already = book.notes.contains {
                $0.siteID == item.site && $0.text == item.text
            }
            guard !already else { continue }
            book.store(LotMemo(
                id: UUID(),
                siteID: item.site,
                text: item.text,
                tag: item.tag,
                modified: Date(),
                photo: nil
            ))
        }
    }

    @MainActor
    private static func installTrail(archive: LotArchive, ledger: ChronicleLedger) {
        guard !ledger.find().contains(where: { $0.title == trailTitle }) else { return }
        guard let central = archive.site("central") else { return }
        var entries = central.events.prefix(3).map { ChronicleEntry.imported($0, from: central) }
        entries.append(ChronicleEntry(
            year: 2009,
            title: "Sample field note",
            note: "Demo proposal: photograph the south elevation before scaffolding goes up.",
            proposal: true,
            siteID: central.id,
            siteName: central.name
        ))
        _ = try? ledger.create(
            trailTitle,
            summary: "Demo timeline packed for Settings → Load sample data.",
            events: entries
        )
    }
}
