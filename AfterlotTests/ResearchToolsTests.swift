import Foundation
import XCTest
@testable import Afterlot

@MainActor final class ResearchToolsTests: XCTestCase {
    private func isolated() throws -> (ResearchVault, UserDefaults) {
        let suite = "Afterlot.ToolsTests.\(UUID().uuidString)"
        let folder = URL.temporaryDirectory.appendingPathComponent(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        addTeardownBlock {
            UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
            if FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        }
        let vault = ResearchVault(folder: folder) { XCTFail($0) }
        return (vault, defaults)
    }

    private func site(_ id: String, _ opened: Int, _ closed: Int, events: [LotEvent] = []) -> LotSite {
        LotSite(id: id, name: "Site \(id)", city: "City \(id)", state: "NY", kind: .mall, status: .closed,
                latitude: 0, longitude: 0, opened: opened, closed: closed, story: "Covered arcade",
                sources: ["https://example.org/archive"], events: events, photos: [])
    }

    private func sample() -> [LotSite] {
        [site("A", 1905, 1920), site("B", 1918, 1934), site("C", 1915, 1915), site("D", 1940, 1980)]
    }

    func testSearchPhrasesExclusionsAndRelevance() async throws {
        let query = ResearchQuery(text: "“MÁIN   Hall” -\"lower level\"")
        let terms = ResearchTerms(query.text)
        XCTAssertEqual(terms.required, ["main hall"])
        XCTAssertEqual(terms.excluded, ["lower level"])
        let records = [
            ResearchRecord(.site("a"), title: "Main", subtitle: "Hall", detail: "Arcade", sites: ["a"]),
            ResearchRecord(.site("b"), title: "Entrance", subtitle: "1913", detail: "The main hall", sites: ["b"]),
            ResearchRecord(.site("c"), title: "Main hall", subtitle: "1913", detail: "Stairs", sites: ["c"]),
            ResearchRecord(.site("d"), title: "Main hall", subtitle: "Lower level", detail: "", sites: ["d"])
        ]
        let result = try await ResearchResults.search(records, query: query, bookmarks: [])
        XCTAssertEqual(result.hits.map(\.id), ["site-c", "site-b"])
        let snippet = terms.excerpt(String(repeating: "a", count: 210) + " Main hall")
        XCTAssertTrue(snippet.contains("Main hall") && snippet.hasPrefix("…"))
        XCTAssertNil(ResearchTerms("arcade 1913").score(records[0], any: false))
        XCTAssertNotNil(ResearchTerms("arcade 1913").score(records[0], any: true))
    }

    func testYearFilterOverlapsAndExcludesUndatedRecords() async throws {
        let records = [
            ResearchRecord(.site("a"), title: "A", subtitle: "", detail: "", sites: ["a"], start: 1905, end: 1966),
            ResearchRecord(.event("a", 0), title: "B", subtitle: "", detail: "", sites: ["a"], start: 1940),
            ResearchRecord(.folder(UUID()), title: "C", subtitle: "", detail: "", sites: ["a"]),
            ResearchRecord(.site("b"), title: "D", subtitle: "", detail: "", sites: ["b"], start: 1941)
        ]
        let query = ResearchQuery(category: .events, from: 1940, through: 1945, savedOnly: true)
        let matches = try await ResearchResults.search(records, query: query, bookmarks: ["a"])
        XCTAssertEqual(matches.hits.map(\.record.title), ["B"])
        XCTAssertEqual(matches.count(nil), 2)
        XCTAssertEqual(matches.count(.sites), 1)
        XCTAssertEqual(matches.count(.folders), 0)
        var dates = ResearchDates(query)
        XCTAssertNil(dates.issue())
        dates.through = "1920"
        XCTAssertNotNil(dates.issue())
        dates.from = "100"
        XCTAssertNotNil(dates.issue())
    }

    func testFullIndexIncludesLibraryAndDistinctCopiesOfTimelineEntries() async throws {
        let (vault, defaults) = try isolated()
        let book = LotNotebook(vault: vault, defaults: defaults)
        let archive = LotArchive()
        await archive.load()
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        let site = try XCTUnwrap(archive.site("packard"))
        let entry = ChronicleEntry.imported(try XCTUnwrap(site.events.first), from: site)
        let volume = try ledger.create("Research", summary: "Early factory", events: [entry])
        _ = try ledger.duplicate(try XCTUnwrap(ledger.volume(volume)))
        XCTAssertTrue(book.store(LotMemo(id: UUID(), siteID: site.id, text: "North end", tag: "Question", modified: Date())))
        XCTAssertTrue(book.storeFolder(LotFolder(id: UUID(), name: "Detroit", symbol: "folder", ids: [site.id])))
        let records = ResearchIndex(archive: archive, book: book, ledger: ledger).build()
        XCTAssertEqual(Set(records.map(\.category)), Set(ResearchCategory.allCases))
        XCTAssertEqual(Set(records.map(\.id)).count, records.count)
        XCTAssertEqual(records.filter { $0.category == .entries }.count, 2)
        let query = ResearchQuery(siteID: site.id, personalOnly: true)
        let matches = try await ResearchResults.search(records, query: query, bookmarks: [])
        XCTAssertEqual(matches.hits.count, 6)
        XCTAssertEqual(matches.relatedSites(in: archive.sites), [site])
        XCTAssertTrue(matches.export().contains("North end"))
        XCTAssertEqual(records.filter { $0.category == .images }.count, archive.photoCount())
    }

    func testLegacyShelfAddsToolsAndResetsCleanly() throws {
        let (vault, defaults) = try isolated()
        let legacy = #"{"saved":["A"],"recent":[],"notes":[],"folders":[],"frames":["existing"]}"#
        defaults.set(Data(legacy.utf8), forKey: "lot.shelf.v1")
        let book = LotNotebook(vault: vault, defaults: defaults)
        XCTAssertTrue(book.practice.marks.isEmpty)
        let item = SavedResearchQuery(name: "Factory", query: ResearchQuery(text: "Packard", from: 1930))
        XCTAssertTrue(book.saveSearch(item))
        XCTAssertFalse(book.saveSearch(SavedResearchQuery(name: " factory ", query: ResearchQuery())))
        XCTAssertTrue(book.saveFrames(["other", "other", "", "existing", "last"]))
        let reopened = LotNotebook(vault: vault, defaults: defaults)
        XCTAssertEqual(reopened.searches, [item])
        XCTAssertEqual(reopened.frames, ["other", "last", "existing"])
        XCTAssertEqual(reopened.saved, ["A"])
        reopened.removeSearch(item.id)
        XCTAssertTrue(LotNotebook(vault: vault, defaults: defaults).searches.isEmpty)
        reopened.reset()
        XCTAssertTrue(LotNotebook(vault: vault, defaults: defaults).saved.isEmpty)
    }

    func testCardsHaveOneAnswerAndNoDuplicateChoices() async throws {
        let archive = LotArchive()
        await archive.load()
        let deck = PracticeDeck(archive: archive.sites)
        let cards = deck.cards(for: archive.sites)
        XCTAssertEqual(Set(cards.map(\.topic)), Set(PracticeTopic.allCases))
        XCTAssertEqual(Set(cards.map(\.id)).count, cards.count)
        for card in cards {
            let options = card.choices()
            XCTAssertTrue((2...4).contains(options.count))
            XCTAssertEqual(Set(options).count, options.count)
            XCTAssertTrue(options.contains(card.answer))
        }
        let settings = PracticeSettings()
        let picked = settings.draw(cards)
        XCTAssertEqual(picked.count, 10)
        XCTAssertEqual(Set(picked.map(\.id)).count, 10)
        XCTAssertEqual(Set(picked.prefix(5).map(\.topic)), Set(PracticeTopic.allCases))
    }

    func testNoOrderingCardForTiesAndNoAmbiguousTitles() {
        let events = [LotEvent(year: 1900, title: "Doors", detail: ""),
                      LotEvent(year: 1900, title: "Ribbon", detail: ""),
                      LotEvent(year: 1905, title: "Stage", detail: ""),
                      LotEvent(year: 1910, title: "Stage", detail: "")]
        let a = site("A", 1900, 1920, events: events)
        let pool = PracticeDeck(archive: [a]).cards(for: [a])
        let questions = pool.filter { $0.topic == .history }
        XCTAssertEqual(questions.count, 2)
        XCTAssertTrue(questions.allSatisfy { $0.answer == "1900" })
    }

    func testPracticeRoundRequiresAnAnswerAndSchedulesMisses() throws {
        let (vault, defaults) = try isolated()
        let book = LotNotebook(vault: vault, defaults: defaults)
        let cards = Array(PracticeDeck(archive: sample()).cards(for: sample()).prefix(2))
        XCTAssertEqual(cards.count, 2)
        var round = PracticeRound(cards)
        round.answer("Unknown option")
        round.advance()
        XCTAssertEqual(round.index, 0)
        round.answer(cards[0].answer)
        round.answer(nil)
        XCTAssertEqual(round.responses.count, 1)
        round.advance()
        XCTAssertFalse(book.finishPractice(round))
        round.answer(nil)
        round.advance()
        let now = Date()
        XCTAssertTrue(book.finishPractice(round, at: now))
        XCTAssertEqual(round.score(), "1 / 2")
        XCTAssertEqual(round.missed().map(\.id), [cards[1].id])
        let restored = LotNotebook(vault: vault, defaults: defaults)
        XCTAssertEqual(restored.practice.summary(cards, at: now).dueCount(), 1)
        var settings = PracticeSettings()
        settings.mode = .mistakes
        XCTAssertEqual(settings.eligible(cards, progress: restored.practice, date: now).map(\.id), [cards[1].id])
        settings.mode = .fresh
        XCTAssertTrue(settings.eligible(cards, progress: restored.practice, date: now).isEmpty)
        restored.clearPractice()
        XCTAssertTrue(LotNotebook(vault: vault, defaults: defaults).practice.marks.isEmpty)
    }

    func testProgressIntervalsAndReset() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var mark = PracticeMark(nextReview: now)
        for days in [1, 3, 7, 14, 30, 30] {
            mark.record(correct: true, at: now, calendar: calendar)
            XCTAssertEqual(mark.nextReview.timeIntervalSince(now), Double(days * 86400))
        }
        mark.record(correct: false, at: now, calendar: calendar)
        XCTAssertEqual(mark.streak, 0)
        XCTAssertTrue(mark.due(at: now))
    }

    func testCoverageAndPeriodBoundaries() throws {
        let series = CensusSeries(sites: sample(), trend: .active, years: 10)
        XCTAssertEqual(series.periods.map(\.count), [1, 2, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(series.busiest().map(\.first), [1910])
        XCTAssertEqual(series.periods[2].change(from: series.periods[1]), "−1")
        XCTAssertFalse(series.periods[1].includes(1920))
        XCTAssertTrue(CensusSeries(sites: [], trend: .active, years: 10).periods.isEmpty)
        let opened = CensusSeries(sites: sample(), trend: .opening, years: 10)
        XCTAssertEqual(opened.periods.map(\.count), [1, 2, 0, 0, 1])
        XCTAssertEqual(opened.rows().count, 6)
        let (vault, defaults) = try isolated()
        let book = LotNotebook(vault: vault, defaults: defaults)
        let ledger = ChronicleLedger(defaults: defaults, vault: vault)
        XCTAssertTrue(book.storeFolder(LotFolder(id: UUID(), name: "Test", symbol: "star", ids: ["A", "B"])))
        let check = CensusCheck(.collected, sites: sample(), links: CensusLinks(book: book, ledger: ledger))
        XCTAssertEqual(check.ratio(), 0.5)
        XCTAssertEqual(check.missing.map(\.id), ["C", "D"])
    }

    func testNonAdditiveStatisticsAndCSVQuoting() {
        let sites = sample()
        let groups = CensusDistribution(sites: sites, dimension: .opened, metric: .typical)
        XCTAssertEqual(groups.total, 15.5)
        XCTAssertTrue(groups.bars.allSatisfy { $0.share == nil })
        XCTAssertEqual(CensusMetric.sources.value(sites), 1)
        XCTAssertEqual(CensusMetric.years.value(sites), 71)
        XCTAssertEqual(CensusMetric.typical.value([]), 0)
        XCTAssertEqual(ChronicleTable.row(["=1", "a,b", "\""]), "\"'=1\",\"a,b\",\"\"\"\"")
    }
}
