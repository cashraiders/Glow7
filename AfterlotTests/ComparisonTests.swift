import XCTest
@testable import Afterlot

@MainActor final class ComparisonTests: XCTestCase {
    private func image(_ file: String, _ year: Int, by author: String = "G. White", source: String = "https://photos.example/a") -> LotPhoto {
        LotPhoto(file: file, year: year, caption: "Facade", author: author, license: "CC BY 4.0", source: source)
    }

    private func record(_ id: String, _ opened: Int, _ closed: Int, dates: [Int] = [],
                        frames: [LotPhoto] = [], sources: [String] = []) -> LotSite {
        let events = dates.enumerated().map {
            LotEvent(year: $0.element, title: "\(id)-\($0.offset)", detail: "Details for \(id)")
        }
        return LotSite(id: id, name: id, city: "Detroit", state: "MI", kind: .cinema, status: .closed,
                       latitude: 0, longitude: 0, opened: opened, closed: closed, story: "Story of \(id)",
                       sources: sources, events: events, photos: frames)
    }

    private func sample() -> PairAnalysis {
        let a = record("One", 1900, 1950, dates: [1900, 1920, 1920, 1950, 1960],
                       frames: [image("1a", 1919), image("1b", 1950)], sources: ["https://example.com/One"])
        let b = record("Two", 1910, 1950, dates: [1910, 1930, 1950, 1959],
                       frames: [image("2a", 1930), image("2b", 1950)], sources: ["https://example.com/Two"])
        return PairAnalysis(a: a, b: b)
    }

    func testChoicePrefersSharedUseAndRecoversAfterDeletion() throws {
        let pair = sample()
        let other = record("Three", 1949, 1980)
        var selection = ComparisonSelection(firstID: pair.a.id)
        XCTAssertNil(selection.resolve(in: []))
        XCTAssertNil(selection.resolve(in: [pair.a]))
        let resolved = try XCTUnwrap(selection.resolve(in: [pair.a, other, pair.b]))
        XCTAssertEqual(resolved.b.id, pair.b.id)
        selection.swap(resolved)
        XCTAssertEqual(selection.firstID, pair.b.id)
        selection.select(resolved.replacing(.first, with: pair.b))
        XCTAssertEqual(selection.secondID, pair.a.id)
        let next = try XCTUnwrap(selection.resolve(in: [pair.a, other]))
        XCTAssertNotEqual(next.a.id, next.b.id)
        XCTAssertEqual(Set([next.a.id, next.b.id]), Set([pair.a.id, other.id]))
    }

    func testCandidateFilterIntersectsFolderSavedAndText() {
        let pair = sample()
        let other = record("Three", 1900, 1910)
        let folder = LotFolder(id: UUID(), name: "Study", symbol: "folder", ids: ["One", "Two"])
        var query = ComparisonQuery(text: "Detroit", restrictions: [.saved, .state], collection: folder.id)
        let sites = [pair.a, pair.b, other]
        XCTAssertTrue(query.results(relativeTo: pair.a, in: sites, saved: ["Three"], folders: [folder]).isEmpty)
        let items = query.results(relativeTo: pair.a, in: sites, saved: ["Two", "Three"], folders: [folder])
        XCTAssertEqual(items.map(\.b.id), ["Two"])
        query.clear()
        XCTAssertEqual(query.results(relativeTo: pair.a, in: sites, saved: [], folders: []).map(\.b.id), ["Two", "Three"])
    }

    func testScaleUsesImageDatesAndDoesNotDivideByZero() {
        let site = record("Zero", 1900, 1900)
        let pair = PairAnalysis(a: site, b: record("Other", 1900, 1900))
        for axis in ComparisonAxis.allCases {
            let scale = ComparisonScale(pair, axis: axis)
            XCTAssertTrue(scale.offset(scale.initial()).isFinite)
            XCTAssertEqual(scale.stops.count, 1)
            XCTAssertNil(scale.change(from: scale.initial(), forward: true))
            XCTAssertEqual(scale.offset(Int.min), 0)
            XCTAssertEqual(scale.offset(Int.max), 1)
            XCTAssertTrue(scale.snapshots(scale.initial()).allSatisfy { $0.phase() == .closed })
        }
        let scale = ComparisonScale(sample(), axis: .opening)
        XCTAssertTrue(scale.stops.contains(19))
        XCTAssertEqual(scale.snapshots(20).map(\.year), [1920, 1930])
        XCTAssertEqual(scale.change(from: 20, forward: false), 19)
        XCTAssertEqual(scale.nearest(to: 18), 19)
    }

    func testYearConversionsAndClosingBoundary() {
        let pair = sample()
        for axis in ComparisonAxis.allCases {
            for year in 1899...1970 {
                let mark = axis.mark(year, for: pair.a)
                XCTAssertEqual(axis.year(at: mark, for: pair.a), year)
            }
        }
        let scale = ComparisonScale(pair, axis: .closing)
        XCTAssertEqual(scale.domain, -50...10)
        XCTAssertEqual(scale.snapshots(-1).map { $0.phase() }, [.operating, .operating])
        XCTAssertEqual(scale.snapshots(0).map { $0.phase() }, [.closed, .closed])
        XCTAssertEqual(scale.snapshots(-41).map { $0.phase() }, [.operating, .future])
    }

    func testEventsRetainSiblingsWhenOneMatchesAndPreserveOrder() {
        let pair = sample()
        var query = ComparisonEvents(search: "Two-1", bothOnly: true)
        let matches = query.groups(pair, axis: .opening)
        XCTAssertEqual(matches.map(\.id), [20])
        XCTAssertEqual(matches.first?.moments.map(\.event.title), ["One-1", "One-2", "Two-1"])
        XCTAssertTrue(query.groups(pair, axis: .calendar).isEmpty)
        query.search = ""
        query.scope = .illustrated
        XCTAssertEqual(query.groups(pair, axis: .calendar).map(\.id), [1950])
        query.scope = .later
        query.newestFirst = true
        query.bothOnly = false
        XCTAssertEqual(query.groups(pair, axis: .calendar).map(\.id), [1960, 1959, 1950])
    }

    func testNearbyMatchesIncludeBoundaryAndCanExcludeExactDates() {
        let pair = sample()
        var query = ComparisonMatchQuery(tolerance: 1, includeExact: true)
        let matches = query.candidates(pair: pair, axis: .calendar)
        XCTAssertEqual(matches.map { $0.offset() }, [0, 1])
        query.includeExact = false
        XCTAssertEqual(query.candidates(pair: pair, axis: .calendar).map(\.firstMark), [1960])
        XCTAssertEqual(query.candidates(pair: pair, axis: .opening).map(\.firstMark), [50])
    }

    func testImageMatchingUsesSignedRelativePositionsAndKeepsManualChoice() throws {
        let pair = sample()
        let calendar = ComparisonGallery(pair: pair, axis: .calendar, media: .all)
        XCTAssertEqual(calendar.sameDates(), [1950])
        XCTAssertEqual(calendar.closestPair()?.a.file, "1b")
        let gallery = ComparisonGallery(pair: pair, axis: .opening, media: .all)
        XCTAssertTrue(gallery.sameDates().isEmpty)
        let earliest = try XCTUnwrap(gallery.closestPair())
        XCTAssertEqual(earliest.difference(in: pair, axis: .opening), 1)
        XCTAssertEqual(earliest.a.file, "1a")
        let selected = earliest.replacing(.first, with: pair.a.photos[1])
        XCTAssertEqual(gallery.resolve(selected, near: 0), selected)
        let empty = ComparisonGallery(pair: pair, axis: .opening, media: .aerial)
        XCTAssertNil(empty.resolve(selected, near: 0))
    }

    func testImageTiesUseEarlierYearAndRespectSpecifiedFrame() {
        let pair = PairAnalysis(a: record("One", 1900, 1950, frames: [image("a", 1920), image("b", 1920)]),
                                b: record("Two", 1900, 1950, frames: [image("x", 1921), image("y", 1919)]))
        let gallery = ComparisonGallery(pair: pair, axis: .calendar, media: .all)
        let match = gallery.match(pair.a.photos[1], on: .first)
        XCTAssertEqual(match?.a.file, "b")
        XCTAssertEqual(match?.b.file, "y")
    }

    func testRankingHandlesTiesMissingDataAndEvenMedian() {
        let pair = sample()
        let empty = record("Zero", 1930, 1950)
        let rank = ComparisonRanking(measure: .closing, sites: [pair.a, pair.b, empty])
        XCTAssertEqual(rank.rows.map(\.rank), [1, 1, 1])
        XCTAssertEqual(rank.fraction(at: 1950), 0)
        let first = ComparisonRanking(measure: .firstImage, sites: [pair.a, pair.b, empty])
        XCTAssertEqual(first.excluded, 1)
        XCTAssertEqual(first.median(), 1924.5)
        XCTAssertEqual(first.position(pair.a)?.rank, 2)
        XCTAssertEqual(first.fraction(at: 1924.5), 0.5)
        XCTAssertNil(ComparisonMeasure.gap.amount(empty))
        XCTAssertEqual(ComparisonMeasure.gap.amount(pair.a), 30)
        XCTAssertEqual(ComparisonMeasure.inUse.amount(pair.b), 1)
    }

    func testCitationGroupsDistinguishHostFromPageAndKeepMissingCredits() throws {
        let a = record("One", 1910, 1950, frames: [image("a", 1940, by: "G.  WHITE")],
                       sources: ["https://www.example.org/x", "https://www.example.org/x", "file:///local"])
        let b = record("Two", 1920, 1960, frames: [image("b", 1960), image("c", 1950, by: "Personal archive")],
                       sources: ["https://example.org/y"])
        let pair = PairAnalysis(a: a, b: b)
        let hosts = CitationIndex(pair: pair, grouping: .host, scope: .history)
        XCTAssertEqual(hosts.common().count, 1)
        XCTAssertEqual(hosts.sections.first?.entries.count, 2)
        let pages = CitationIndex(pair: pair, grouping: .url, scope: .history)
        XCTAssertEqual(pages.common().count, 0)
        XCTAssertEqual(pages.filtered(pair: pair, search: "", overlap: .second).first?.title, "https://example.org/y")
        let creators = CitationIndex(pair: pair, grouping: .author, scope: .history)
        XCTAssertEqual(creators.missing.count, 1)
        XCTAssertEqual(try XCTUnwrap(creators.common().first).entries.count, 2)
    }

    func testReportRespectsSelectedChaptersAndKeepsCredits() {
        let pair = sample()
        var report = ComparisonReport(pair: pair)
        report.apply(.complete)
        let full = report.body()
        XCTAssertTrue(full.contains("Details for One"))
        XCTAssertTrue(full.contains("CC BY 4.0"))
        XCTAssertTrue(full.contains("https://example.com/One"))
        report.chapters = [.events]
        report.includeDetails = false
        report.alignedOnly = true
        report.axis = .opening
        let text = report.body()
        XCTAssertTrue(text.contains("One-1"))
        XCTAssertTrue(text.contains("Two-1"))
        XCTAssertFalse(text.contains("One-4"))
        XCTAssertFalse(text.contains("Details for One"))
        XCTAssertFalse(text.contains("https://"))
        report.title = "Report/1:\nFactory"
        XCTAssertFalse(report.filename().contains("/"))
        XCTAssertFalse(report.filename().contains("\n"))
    }
}
