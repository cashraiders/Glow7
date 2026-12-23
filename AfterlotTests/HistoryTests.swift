import XCTest
import ImageIO
@testable import Afterlot

@MainActor final class HistoryTests: XCTestCase {
    private let source = "https://detroitmi.gov/"
    private let rights = "https://creativecommons.org/licenses/by/3.0/"

    private func photo(_ year: Int, file: String? = nil) -> LotPhoto {
        LotPhoto(file: file ?? "facade-\(year).jpg", year: year, caption: "Column grid",
                 author: "Archive", license: "CC BY 3.0", source: source, licenseURL: rights)
    }

    private func site(_ id: String = "works", _ opened: Int = 1901, _ closed: Int = 1958,
                      photos: [LotPhoto] = []) -> LotSite {
        LotSite(id: id, name: id.capitalized, city: "Detroit", state: "MI", kind: .factory,
                status: .partial, latitude: 42, longitude: -83, opened: opened, closed: closed,
                story: "Reinforced concrete", sources: [source], events: [
                    LotEvent(year: opened, title: "Opening", detail: "First shift"),
                    LotEvent(year: closed, title: "Closure", detail: "Last shift")
                ], photos: photos)
    }

    func testYearEndStatusIsExclusiveEvenForSameYearClosure() {
        let works = site()
        let other = site("depot", 1958, 1958)
        let index = YearIndex(sites: [other, works])
        XCTAssertEqual(index.phase(works, 1900), .future)
        XCTAssertEqual(index.phase(works, 1901), .operating)
        XCTAssertEqual(index.phase(works, 1957), .operating)
        XCTAssertEqual(index.groups(at: 1958)[.closed], [works, other])
        for year in [1900, 1901, 1957, 1958, 1959] {
            for record in [works, other] {
                XCTAssertEqual(TimePhase.allCases.filter { $0.includes(record, in: year) }.count, 1)
            }
        }
    }

    func testIndexDeduplicatesYearStopsButRetainsEveryMoment() {
        let index = YearIndex(sites: [site(), site("depot", 1958, 1958), site("mill", 1959, 1960)])
        XCTAssertEqual(index.years, [1901, 1958, 1959, 1960])
        XCTAssertEqual(index.available(1950), [1958, 1959])
        XCTAssertEqual(index.available(1960), [1960])
        XCTAssertEqual(index.decadeStarts().first, 1900)
        XCTAssertEqual(Set(index.at(1958).map(\.id)).count, 3)
        XCTAssertEqual(index.prior(to: 1958), 1901)
        XCTAssertEqual(index.next(after: 1958), 1959)
        XCTAssertNil(index.prior(to: 1901))
        XCTAssertNil(index.next(after: 1960))
        XCTAssertTrue(index.at(1957).isEmpty)
    }

    func testYearScrubbingRoundTripsAndClampsEmptyAndPopulatedIndexes() {
        for index in [YearIndex(sites: []), YearIndex(sites: [site()])] {
            XCTAssertLessThan(index.first, index.latest)
            XCTAssertEqual(index.lane(index.first - 10), 0)
            XCTAssertEqual(index.lane(index.latest + 10), 1)
            XCTAssertEqual(index.value(-25, width: 0), index.first)
            XCTAssertEqual(index.value(410, width: 320), index.latest)
            for year in index.first...index.latest {
                XCTAssertEqual(index.value(index.lane(year) * 317, width: 317), year)
            }
        }
    }

    func testYearReportContainsOnlyThatYearsEventsAndOccupiedGroups() {
        let index = YearIndex(sites: [site(), site("mill", 1960, 1970)])
        let report = index.text(1958, groups: index.groups(at: 1958))
        XCTAssertTrue(report.contains("Works · Closure\nLast shift"))
        XCTAssertTrue(report.contains("Yet to open\nMill"))
        XCTAssertTrue(report.contains("Closed\nWorks"))
        XCTAssertFalse(report.contains("First shift"))
        XCTAssertFalse(report.contains("In use"))
    }

    func testPairIntervalArithmeticIsSymmetricAtEachBoundary() {
        for (start, end, overlap, gap) in [(1901, 1958, 57, 0), (1910, 1940, 30, 0),
                                            (1957, 1982, 1, 0), (1958, 1982, 0, 0),
                                            (1959, 1982, 0, 1), (1978, 1982, 0, 20)] {
            let a = site(), b = site("mill", start, end)
            for pair in [PairAnalysis(a: a, b: b), PairAnalysis(a: b, b: a)] {
                XCTAssertEqual(pair.sharedYears(), overlap)
                XCTAssertEqual(pair.gap(), gap)
                if start == 1958 { XCTAssertTrue(pair.overlapText().contains("year the other closed")) }
                if gap + overlap == 1 { XCTAssertTrue(pair.overlapText().contains("1 year ")) }
                if start == 1901 {
                    XCTAssertEqual(pair.openingText(), "Both opened in 1901.")
                    XCTAssertEqual(pair.durationText(), "Both operated for 57 years.")
                }
            }
        }
    }

    func testPairExportRetainsMultipleEventsButOnlyOneCopyOfASharedSource() {
        let a = site(), b = site("depot", 1958, 1958)
        let pair = PairAnalysis(a: a, b: b)
        XCTAssertEqual(pair.sharedEvents(), [1958])
        let report = pair.export(YearIndex(sites: [a, b]), year: 1940)
        XCTAssertTrue(report.contains("1940 · In use"))
        XCTAssertTrue(report.contains("1940 · Yet to open"))
        XCTAssertTrue(report.contains("1958\nWorks · Closure\nDepot · Opening · Closure"))
        XCTAssertEqual(report.components(separatedBy: source).count, 2)
    }

    func testNearestImageUsesCatalogOrderForTiesAndNeverInventsAFrame() {
        let a = site(photos: [photo(1920), photo(1900), photo(1970)])
        let b = site("depot")
        let pair = PairAnalysis(a: a, b: b)
        XCTAssertEqual(pair.nearest(a, to: 1910)?.year, 1920)
        XCTAssertEqual(pair.nearest(a, to: 1909)?.year, 1900)
        XCTAssertEqual(pair.nearest(a, to: 2020)?.year, 1970)
        XCTAssertNil(pair.nearest(b, to: 1910))
    }

    func testEventScopeAdjustsCrossingBoundsAndPreservesOpenEndedDescriptions() {
        let volume = ChronicleVolume(title: "City", description: "")
        var scope = ChronicleScope(search: " \n")
        XCTAssertFalse(scope.normalized().active())
        scope.begin(1970)
        scope.end(1965)
        XCTAssertEqual(scope.firstYear, 1965)
        XCTAssertEqual(scope.descriptor(volume), "1965")
        scope.begin(1990)
        XCTAssertEqual(scope.lastYear, 1990)
        scope.end(nil)
        XCTAssertEqual(scope.descriptor(volume), "From 1990")
        scope.begin(nil)
        scope.end(1999)
        XCTAssertEqual(scope.descriptor(volume), "Through 1999")
    }

    func testScopeCombinesCitationChangesYearCaptionAndSiteWithoutMutatingSavedEvents() {
        let record = site(photos: [photo(1901), photo(1958)])
        var entries = record.events.map { ChronicleEntry.imported($0, from: record) }
        entries[0].note = "Alternate account"
        let volume = ChronicleVolume(title: "City", description: "", entries: entries)
        let archive = LotArchive()
        var filter = ChronicleScope(search: " GRID ", firstYear: 1901, lastYear: 1958,
                                    category: .edits, site: record.id, imagesOnly: true)
        let subset = filter.apply(to: volume, in: archive)
        XCTAssertEqual(subset.id, volume.id)
        XCTAssertEqual(subset.entries, [entries[0]])
        XCTAssertEqual(filter.descriptor(volume), "GRID · Edited records · With images · Works · 1901–1958")
        filter.category = .records
        XCTAssertEqual(filter.matches(volume, in: archive), entries)
        filter.begin(1958)
        XCTAssertEqual(filter.matches(volume, in: archive), [entries[1]])
        filter.site = "removed"
        XCTAssertEqual(filter.selectedSite(volume), "Removed site")
        XCTAssertTrue(filter.matches(volume, in: archive).isEmpty)
        XCTAssertEqual(volume.entries, entries)
    }

    func testNotesProposalsAndDeletedPersonalImagesStayDistinct() {
        let memo = ChronicleEntry(year: 1990, title: "Entrance", note: "West",
                                  siteID: "local-former", photo: photo(1990, file: "user-removed.jpg"))
        let plan = ChronicleEntry(year: 2030, title: "Reuse", note: "Workshops", proposal: true)
        let book = ChronicleVolume(title: "City", description: "", entries: [memo, plan])
        let archive = LotArchive()
        XCTAssertEqual(ChronicleScope(category: .notes).matches(book, in: archive), [memo])
        XCTAssertEqual(ChronicleScope(category: .proposals).matches(book, in: archive), [plan])
        XCTAssertTrue(ChronicleScope(imagesOnly: true).matches(book, in: archive).isEmpty)
        XCTAssertNil(book.cover(in: archive))
    }

    func testEditedCitationPreservesOriginalIdentityAndDeduplicatesReferences() {
        var record = site(photos: [photo(1901)])
        record.drawing = photo(1901, file: "plan.jpg")
        var entry = ChronicleEntry.imported(record.events[0], from: record)
        XCTAssertEqual(entry.photo?.file, "plan.jpg")
        XCTAssertFalse(entry.hasEdits())
        entry.year = 1902
        entry.title = "Revised opening"
        let volume = ChronicleVolume(title: "Opening dates", description: "", entries: [entry])
        XCTAssertEqual(volume.missing(record.events, at: record), [record.events[1]])
        XCTAssertEqual(entry.references(), [source, rights])
        XCTAssertTrue(volume.shareText().contains("Based on 1901 — Opening"))
        XCTAssertTrue(volume.shareText().contains("[1] \(source)\n[2] \(rights)"))
    }

    func testSearchCombinesWordsAcrossFieldsAndRetainsKindWhenClearingRules() {
        var works = site()
        works.drawing = photo(1911)
        let items = [works, site("local-yard"), site("depot")]
        let book = LotNotebook()
        var filter = ArchiveFilter(kind: .factory, status: .partial, order: .age, state: "MI",
                                   plans: true, search: "   detroit\nOPENING  concrete ")
        XCTAssertEqual(filter.apply(items, book: book), [works])
        XCTAssertEqual(filter.count(items, book: book), 1)
        filter.user = true
        XCTAssertTrue(filter.apply(items, book: book).isEmpty)
        filter.plans = false
        XCTAssertEqual(filter.apply(items, book: book).map(\.id), ["local-yard"])
        filter.clearRules()
        XCTAssertFalse(filter.hasRules())
        XCTAssertEqual(filter.kind, .factory)
        XCTAssertFalse(filter.changesOrder())
        XCTAssertEqual(filter.apply(items, book: book), items)
        filter.search += " cinema"
        XCTAssertEqual(filter.count(items, book: book), 0)
    }

    func testArchiveOrderDistinguishesLifespanOpeningAndClosing() {
        let a = site("yard", 1921, 1990), b = site("depot", 1900, 1901), c = site("mill", 1910, 1985)
        let records = [a, c, b]
        XCTAssertEqual(ShelfOrder.curated.arrange(records), records)
        XCTAssertEqual(ShelfOrder.alphabetical.arrange(records), [b, c, a])
        XCTAssertEqual(ShelfOrder.age.arrange(records), [b, c, a])
        XCTAssertEqual(ShelfOrder.closing.arrange(records), [a, c, b])
        XCTAssertEqual(ShelfOrder.span.arrange(records), [c, a, b])
    }

    func testPersonalDatesRequireFourDecimalDigitsAndNoFutureYears() {
        XCTAssertEqual(EntryProof.date(" ١٩٥٨\n"), 1958)
        XCTAssertEqual(EntryProof.date("1000"), 1000)
        XCTAssertEqual(EntryProof.date(String(EntryProof.currentYear)), EntryProof.currentYear)
        for raw in ["", "999", "0999", "19 8", "-198", "19000", String(EntryProof.currentYear + 1)] {
            XCTAssertNil(EntryProof.date(raw), raw)
        }
        var draft = EntryProof(site())
        draft.closed = draft.opened
        XCTAssertNil(draft.dateIssue())
        draft.closed = "1900"
        XCTAssertEqual(draft.firstIssue()?.anchor, .dates)
        XCTAssertNil(draft.record(revising: nil))
    }

    func testPersonalRecordTrimsFieldsPreservesIDAndCannotReplaceCatalog() throws {
        let original = site()
        var draft = EntryProof(original)
        draft.name = "  Canal Works\n"
        draft.city = " Detroit "
        draft.latitude = "42,5"
        draft.longitude = "−83,25"
        XCTAssertNil(draft.record(revising: original))
        let record = try XCTUnwrap(draft.record(revising: nil))
        XCTAssertTrue(record.owned())
        XCTAssertEqual(record.name, "Canal Works")
        XCTAssertEqual(record.city, "Detroit")
        XCTAssertEqual(record.latitude, 42.5)
        XCTAssertEqual(record.longitude, -83.25)
        XCTAssertEqual(record.events.map(\.title), ["Canal Works opens", "Canal Works closes"])
        draft.history = "Retained framing"
        XCTAssertEqual(draft.record(revising: record)?.id, record.id)
    }

    func testCoordinatesMayBeAbsentOrAtLimitsButMustBeFiniteAndPaired() {
        var draft = EntryProof(site())
        for (latitude, longitude) in [("", ""), ("90", "-180"), ("-90", "180"), ("0", "24")] {
            draft.latitude = latitude
            draft.longitude = longitude
            XCTAssertNil(draft.coordinateIssue())
        }
        for (latitude, longitude) in [("0", "0"), ("", "1"), ("10", ""), ("NaN", "8"),
                                      ("-90.001", "0"), ("55", "180.001"), ("48", "inf")] {
            draft.latitude = latitude
            draft.longitude = longitude
            XCTAssertEqual(draft.firstIssue()?.anchor, .coordinates)
        }
    }

    func testPhotoSourceRequiresAWebHostWithoutCredentials() {
        XCTAssertEqual(EntryProof.sourceLink(" \(source) ")?.absoluteString, source)
        for value in ["file:///tmp/album", "https://localhost/", "https://a..b/",
                      "https://reader@detroitmi.gov/", "https://detroitmi.gov/a b",
                      source + String(repeating: "a", count: 2048)] {
            XCTAssertNil(EntryProof.sourceLink(value), value)
        }
    }

    func testPersonalPhotoLimitsIdentifyTheOffendingImageAndPreserveDefaultCredit() throws {
        var draft = EntryProof(site())
        let blank = EntryNegative(file: "user-a.jpg", year: "1971")
        let frame = try XCTUnwrap(blank.image(site: "Mill", number: 2))
        XCTAssertEqual(frame.caption, "Mill · View 2")
        XCTAssertFalse(EntryNegative(frame).hasCredit())
        var other = EntryNegative(file: "user-b.jpg", year: "1981")
        other.caption = String(repeating: "x", count: 160)
        other.credit = String(repeating: "y", count: 120)
        XCTAssertNil(other.issue())
        other.credit += "z"
        XCTAssertNotNil(other.creditIssue())
        other.credit = ""
        other.caption += "z"
        draft.negatives = [blank, other]
        XCTAssertEqual(draft.firstIssue()?.anchor, .images)
        XCTAssertEqual(draft.firstIssue()?.file, other.id)
        XCTAssertNil(draft.record(revising: nil))
    }

    func testFilmstripReordersCoverAndFillsOnlyUndatedPhotos() throws {
        let frames = [photo(1901, file: "user-a.jpg"), photo(1910, file: "user-b.jpg")]
        let original = site("local-works", photos: frames)
        let intake = EntryIntake(original)
        XCTAssertFalse(intake.dirty())
        intake.choose(frames[1].file)
        intake.move(to: 99)
        XCTAssertEqual(intake.current(), 1)
        intake.move(to: 0)
        XCTAssertEqual(intake.current(), 0)
        intake.draft.negatives[0].year = " "
        XCTAssertEqual(intake.undatedCount(), 1)
        intake.fillUndated(1911)
        XCTAssertEqual(intake.draft.negatives.map(\.year), ["1911", "1901"])
        intake.remove(frames[1].file)
        XCTAssertEqual(intake.selected, frames[0].file)
        let updated = try XCTUnwrap(intake.draft.record(revising: original))
        XCTAssertEqual(intake.missing(from: updated), [frames[1].file])
        intake.remove(frames[0].file)
        XCTAssertNil(intake.selected)
        XCTAssertEqual(intake.available(), EntryProof.maximum)
    }

    func testComparisonMaintainsDistinctFramesAndResetsLensWhenChangingLayers() {
        var record = site(photos: [photo(1958), photo(1901)])
        record.aerial = [photo(2004)]
        let model = LightTableModel(LightRequest(site: record, layer: .street, compare: true))
        XCTAssertEqual(model.first?.year, 1901)
        XCTAssertEqual(model.last?.year, 1958)
        XCTAssertEqual(model.activeLayers(), [.street])
        model.setFirst(photo(1958))
        XCTAssertEqual(model.last?.year, 1901)
        model.setLast(photo(1958))
        XCTAssertEqual(model.imageNumber(), "1 / 2")
        model.split = 0.21
        model.lensY = 0.77
        model.choose(.aerial)
        XCTAssertEqual(model.split, 0.5)
        XCTAssertEqual(model.lensY, 0.5)
        XCTAssertFalse(model.comparing)
        XCTAssertFalse(model.canCompare())
        XCTAssertEqual(model.activeLayers(), [.street, .aerial])
    }

    func testPlanOpensInIsolationAndLastFrameSelectionCanStartAComparison() {
        var record = site(photos: [photo(1958), photo(1901)])
        record.drawing = photo(1911)
        let plan = LightTableModel(LightRequest(site: record, layer: .street, photo: record.drawing))
        XCTAssertTrue(plan.activeLayers().isEmpty)
        XCTAssertFalse(plan.canCompare())
        XCTAssertEqual(plan.first, record.drawing)
        let model = LightTableModel(LightRequest(site: record, layer: .street, photo: photo(1958)))
        model.toggleComparison()
        XCTAssertEqual(model.last?.year, 1901)
        XCTAssertNotEqual(model.first, model.last)
    }

    func testMediaRejectsInvalidNamesAndUnreadableBytes() {
        let maximum = "user-" + String(repeating: "x", count: 111) + ".JPG"
        XCTAssertTrue(LotMedia.isValidName(maximum))
        for file in ["x" + maximum, "../user.jpg", "user-a/b.jpg", "user-.gif", "user-a..b.png", "user-λ.jpg"] {
            XCTAssertFalse(LotMedia.isValidName(file), file)
            XCTAssertNil(LotMedia.url(file))
        }
        XCTAssertThrowsError(try LotMedia.save(Data(), file: "archive.jpg"))
        XCTAssertThrowsError(try LotMedia.prepare(Data([0, 1, 2])))
    }

    func testPreparedPhotoDownsamplesAndCanBeReadFromIsolatedStorage() async throws {
        try XCTSkipUnless(LotDefaults.testing)
        let name = "user-\(UUID().uuidString).jpg"
        defer { LotMedia.discard([name]) }
        let url = try XCTUnwrap(LotMedia.url("packard-1905.jpg"))
        let encoded = try LotMedia.prepare(Data(contentsOf: url))
        try LotMedia.save(encoded, file: name)
        let local = try XCTUnwrap(LotMedia.url(name))
        XCTAssertEqual(try Data(contentsOf: local), encoded)
        let decoder = LotDecoder()
        let preview = await decoder.image(name, pixels: 96)
        let image = try XCTUnwrap(preview)
        XCTAssertEqual(max(image.width, image.height), 96)
        LotMedia.discard([name])
        await decoder.clear()
        let missing = await decoder.image(name, pixels: 96)
        XCTAssertNil(missing)
    }
}
