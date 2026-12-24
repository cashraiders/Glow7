import XCTest
@testable import Afterlot

@MainActor final class ImageIndexTests: XCTestCase {
    private func image(_ file: String, _ year: Int, author: String = "R. Harris", source: String? = nil,
                       caption: String = "A quiet waiting room", license: String = "CC BY") -> LotPhoto {
        LotPhoto(file: file, year: year, caption: caption, author: author, license: license,
                 source: source ?? "https://example.org/\(file)", licenseURL: "https://example.org/license")
    }

    private func site(_ id: String, _ photos: [LotPhoto]) -> LotSite {
        LotSite(id: id, name: "Central", city: "Detroit", state: "MI", kind: .other, status: .closed,
                latitude: 42, longitude: -83, opened: 1900, closed: 1950, story: "Private research notes", sources: [],
                events: [LotEvent(year: 1900, title: "Opening", detail: "Before"),
                         LotEvent(year: 1950, title: "Closing", detail: "After")], photos: photos)
    }

    private func sample() -> [IndexedPhoto] {
        let first = site("a", [image("a.jpg", 1900), image("b.jpg", 1925, author: "Adams"), image("c.jpg", 1950)])
        let second = site("local-b", [image("d.jpg", 2020, author: "Adams", caption: "Waterfront")])
        return IndexedPhoto.catalog([first, second])
    }

    func testEveryBundledPhotoIndexedAndReadable() async throws {
        let archive = LotArchive()
        await archive.load()
        let sites = archive.sites.filter { !$0.owned() }
        let items = IndexedPhoto.catalog(sites)
        XCTAssertEqual(items.count, sites.flatMap { $0.withDrawings() }.count)
        XCTAssertEqual(Set(items.map(\.medium)), Set(IndexMedium.allCases))
        let headers = try await ImageHeaderReader().load(items.map(\.id))
        XCTAssertEqual(headers.count, items.count)
        XCTAssertFalse(headers.isEmpty)
        let plan = try XCTUnwrap(items.first { $0.medium == .plan })
        let request = LightRequest(site: plan.site, layer: plan.medium.viewerLayer(), photo: plan.photo)
        XCTAssertEqual(LightTableModel(request).plan, plan.photo)
        XCTAssertNil(ImageHeader.read("../bad.jpg"))
    }

    func testFileIdentityAndPeriodBoundaries() {
        var record = site("a", [image("a.jpg", 1899), image("b.jpg", 1900), image("c.jpg", 1950)])
        record.satellite = [image("d.jpg", 1951)]
        record.aerial = [image("a.jpg", 1910)]
        let frames = IndexedPhoto.catalog([record])
        XCTAssertEqual(frames.map(\.id), ["a.jpg", "b.jpg", "c.jpg", "d.jpg"])
        XCTAssertEqual(frames.map { $0.period() }, [.before, .active, .closure, .later])
        XCTAssertEqual(frames[0].yearContext(), "1 year before opening")
        XCTAssertEqual(frames[3].yearContext(), "1 year after closing")
        XCTAssertEqual(frames[1].sameYearEvents().map(\.title), ["Opening"])
        XCTAssertEqual(sample()[1].nearestEvent()?.year, 1900)
        let sides = frames[1].adjacent(in: frames)
        XCTAssertEqual(sides.earlier?.id, "a.jpg")
        XCTAssertEqual(sides.later?.id, "c.jpg")
        XCTAssertNil(frames[2].adjacent(in: frames).later)
    }

    func testScopedPhrasesExclusionsAndPartialQuotes() {
        let images = sample()
        let query = ImageSearch("Detroit “waiting room” -Adams", field: .anywhere)
        XCTAssertEqual(images.filter(query.matches).map(\.id), ["a.jpg", "c.jpg"])
        XCTAssertFalse(ImageSearch("Detroit", field: .caption).matches(images[0]))
        XCTAssertTrue(ImageSearch("\"quiet waiting", field: .caption).matches(images[0]))
        XCTAssertFalse(ImageSearch("room -\"quiet waiting\"", field: .caption).matches(images[0]))
        XCTAssertTrue(ImageSearch("example.org", field: .credit).matches(images[0]))
        XCTAssertTrue(ImageSearch("d.jpg", field: .file).matches(images[3]))
        XCTAssertFalse(ImageSearch("quiet", field: .creator).matches(images[0]))
    }

    func testFacetsUnionWithinAndIntersectAcrossCategories() {
        let catalog = ImageCatalog(images: sample())
        var filter = ImageFilter()
        let author = ImageFacetValue("Adams")
        filter.toggle(author, for: .creator)
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["b.jpg", "d.jpg"])
        let site = ImageFacetValue("Central", key: "a")
        filter.toggle(site, for: .site)
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["b.jpg"])
        let groups = catalog.options(.creator, filter: filter)
        XCTAssertEqual(groups.map { $0.images.count }, [1, 2])
        filter.toggle(ImageFacetValue("R. Harris"), for: .creator)
        XCTAssertEqual(filter.matches(catalog).count, 3)
        filter.toggle(site, for: .site)
        XCTAssertEqual(filter.matches(catalog).count, 4)
        XCTAssertEqual(filter.active(), [.creator])
        filter.clear(.creator)
        XCTAssertEqual(filter, ImageFilter())
    }

    func testUnavailableChoiceCanBeRemovedAndScopeRestrictsResults() {
        let catalog = ImageCatalog(images: sample(), marks: .init(saved: ["a.jpg"], savedSites: ["a"], annotated: ["b.jpg"]))
        var filter = ImageFilter()
        filter.scope = .saved
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["a.jpg"])
        filter.scope = .sites
        XCTAssertEqual(filter.matches(catalog).count, 3)
        filter.scope = .noted
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["b.jpg"])
        filter.toggle(ImageFacetValue("Former name"), for: .creator)
        XCTAssertTrue(filter.matches(catalog).isEmpty)
        XCTAssertTrue(catalog.options(.creator, filter: filter).contains { $0.value.title == "Former name" && $0.images.isEmpty })
        filter.resetFilters()
        XCTAssertEqual(filter.matches(catalog).count, 4)
    }

    func testDateRangeCrossingKeepsEndpointsConsistent() {
        var filter = ImageFilter()
        let catalog = ImageCatalog(images: sample())
        filter.setFrom(1925)
        filter.setThrough(1950)
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["b.jpg", "c.jpg"])
        filter.setThrough(1900)
        XCTAssertEqual(filter.from, 1900)
        filter.setFrom(2020)
        XCTAssertEqual(filter.through, 2020)
        XCTAssertEqual(filter.dateLabel(), "2020")
        filter.clearYears()
        XCTAssertNil(filter.dateLabel())
    }

    func testHeaderAndMetadataFindingsAreIndependent() {
        let page = "https://example.org/page"
        let record = site("a", [image("a.jpg", 1920, source: page), image("b.jpg", 1930, source: page),
                                 image("c.jpg", 1940, author: "", source: "file:///private.txt", caption: "", license: "")])
        let frames = IndexedPhoto.catalog([record])
        let before = ImageAudit(images: frames, headers: nil)
        XCTAssertEqual(before.findings(frames[0]), [.repeatedSource])
        let small = ImageHeader(width: 600, height: 400, bytes: 42)
        let large = ImageHeader(width: 1024, height: 1024, bytes: 500)
        XCTAssertEqual(small.aspectRatio(), "3∶2")
        XCTAssertEqual(large.orientation(), "Square")
        let catalog = ImageCatalog(images: frames, headers: ["a.jpg": small, "b.jpg": large])
        XCTAssertTrue(catalog.audit.findings(frames[0]).contains(.small))
        XCTAssertEqual(catalog.audit.findings(frames[2]), [.author, .caption, .license, .sourceURL, .unreadable])
        XCTAssertEqual(catalog.audit.flagged(in: frames).count, 3)
        XCTAssertEqual(catalog.audit.matching(.repeatedSource, in: frames).count, 2)
        XCTAssertEqual(ImageOrder.size.sorted(frames, audit: catalog.audit).map(\.id), ["b.jpg", "a.jpg", "c.jpg"])
        var filter = ImageFilter()
        filter.finding = .unreadable
        XCTAssertEqual(filter.matches(catalog).map(\.id), ["c.jpg"])
    }

    func testContactSheetPreservesOrderAcrossQueriesAndPrunesRemovedFiles() {
        let images = sample()
        var sheet = ImageSelection()
        sheet.include([images[1], images[3], images[1]])
        sheet.invert([images[0], images[1]])
        XCTAssertEqual(sheet.order, ["d.jpg", "a.jpg"])
        sheet.move(from: IndexSet(integer: 0), to: 2)
        XCTAssertEqual(sheet.position(images[0]), 1)
        sheet.include(images)
        XCTAssertEqual(sheet.selectedCount(in: images), 4)
        sheet.arrange(.newest, in: ImageCatalog(images: images))
        XCTAssertEqual(sheet.order, ["d.jpg", "c.jpg", "b.jpg", "a.jpg"])
        let revised = ImageCatalog(images: [images[0], images[2]])
        XCTAssertEqual(sheet.entries(in: revised).map(\.id), ["c.jpg", "a.jpg"])
        sheet.prune(keeping: Set(revised.images.map(\.id)))
        XCTAssertEqual(sheet.order, ["c.jpg", "a.jpg"])
    }

    func testReviewQueueWrapsWithoutReturningCurrentImage() {
        let images = sample()
        let queue = ImageReviewQueue(images: images, audit: ImageAudit(images: images, headers: nil))
        XCTAssertEqual(queue.nextSite(after: 1), 3)
        XCTAssertEqual(queue.nextSite(after: 3), 0)
        XCTAssertNil(queue.nextFinding(after: 0))
        XCTAssertEqual(queue.nextUnmarked(after: 3, saved: ["a.jpg"]), 1)
        XCTAssertNil(queue.nextUnmarked(after: 0, saved: ["b.jpg", "c.jpg", "d.jpg"]))
        XCTAssertNil(queue.nextSite(after: -1))
    }

    func testPairNeverShowsTheSameFrameTwice() throws {
        let images = sample()
        XCTAssertNil(ImagePair([images[0]]))
        var pair = try XCTUnwrap(ImagePair(images))
        pair.chooseFirst(1)
        XCTAssertEqual(pair.first, 1)
        XCTAssertEqual(pair.second, 0)
        XCTAssertEqual(pair.nextAvailable(), 2)
        pair.chooseSecond(1)
        XCTAssertEqual(pair.first, 0)
        pair.chooseFirst(100)
        XCTAssertEqual(pair.first, 0)
        XCTAssertEqual(pair.elapsed(), "25 years apart")
        XCTAssertTrue(pair.matchSummary().contains("Same site"))
        XCTAssertNil(ImagePair(Array(images.prefix(2)))?.nextAvailable())
    }

    func testCreditExportIsOptInForPersonalDataAndExcludesPrivateFields() throws {
        let images = sample()
        let header = ImageHeader(width: 1920, height: 1080, bytes: 12345)
        let audit = ImageAudit(images: images, headers: ["a.jpg": header])
        var options = ImageCitationList()
        XCTAssertEqual(options.records(images, audit: audit).count, 3)
        options.includePersonal = true
        options.includeSize = true
        options.format = .json
        let records = options.records(images, audit: audit)
        let text = try options.serialize(records)
        XCTAssertFalse(text.contains("Private research notes"))
        XCTAssertFalse(text.contains("latitude"))
        let decoded = try JSONDecoder().decode([ImageCitation].self, from: Data(text.utf8))
        XCTAssertEqual(decoded.map(\.number), [1, 2, 3, 4])
        XCTAssertTrue(decoded.allSatisfy { $0.file == nil })
        XCTAssertEqual(decoded.first?.width, 1920)
        options.includeFile = true
        XCTAssertEqual(options.records(images, audit: audit).last?.file, "d.jpg")
    }

    func testCSVQuotesCellsAndEscapesSpreadsheetFormulas() throws {
        let image = image("a.jpg", 1950, author: " =SUM(2,3)", caption: "A \"quiet\"\nroom")
        let catalog = ImageCatalog(images: IndexedPhoto.catalog([site("a", [image])]))
        var options = ImageCitationList()
        options.format = .csv
        let csv = try options.serialize(options.records(catalog.images, audit: catalog.audit))
        XCTAssertTrue(csv.contains("\"' =SUM(2,3)\""))
        XCTAssertTrue(csv.contains("\"A \"\"quiet\"\"\nroom\""))
        XCTAssertTrue(csv.hasSuffix("\r\n"))
    }
}
