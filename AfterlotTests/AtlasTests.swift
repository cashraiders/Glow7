import Foundation
import XCTest
@testable import Afterlot

@MainActor final class AtlasTests: XCTestCase {
    private func site(_ id: String, _ latitude: Double, _ longitude: Double,
                      city: String = "Village", region: String = "A") -> LotSite {
        LotSite(id: id, name: id, city: city, state: region, kind: .factory, status: .closed,
                latitude: latitude, longitude: longitude, opened: 1900, closed: 1960,
                story: "Assembly", sources: [], events: [], photos: [])
    }

    private func sample() -> AtlasIndex {
        AtlasIndex(sites: [
            site("a", 0, 1), site("b", 0, 2), site("c", 0, 4, region: "B"),
            site("local-d", 2, 1, city: "Town"), site("missing", 0, 0)
        ])
    }

    func testOverlappingMarkersGroupWithoutLosingStopsOrMovingTheirAnchor() {
        let pins = sample().pins
        let groups = AtlasMarkerGroup.group(pins, diameter: 44) { pin in
            CGPoint(x: pin.id == "c" ? 64 : pin.id == "b" ? 21 : 20, y: 30)
        }
        XCTAssertEqual(groups.map(\.id), ["a", "c"])
        XCTAssertEqual(groups.first?.members.map(\.id), ["a", "b", "local-d"])
        XCTAssertEqual(groups.first?.position.x, 20)
        XCTAssertEqual(groups.first?.includes("local-d"), true)
        XCTAssertEqual(groups.last?.includes("b"), false)
    }

    func testCoordinatesRejectMissingAndInvalidEntries() {
        let index = AtlasIndex(sites: [
            site("missing", 0, 0), site("equator", 0, -180), site("pole", 90, 0),
            site("invalid", .nan, 1), site("beyond", 1, -181), site("north", 90.01, 2)
        ])
        XCTAssertEqual(index.pins.map(\.id), ["equator", "pole"])
        XCTAssertEqual(index.pin("pole")?.supportsMapTiles(), false)
        XCTAssertEqual(index.pin("equator")?.supportsMapTiles(), true)
        XCTAssertEqual(index.missing.count, 4)
        XCTAssertEqual(index.ordered(["pole", "pole", "missing", "equator"]).map(\.id), ["pole", "equator"])
        XCTAssertNil(AtlasIndex(sites: []).origin(nil))
    }

    func testDistanceBearingAndDegenerateCases() throws {
        let a = AtlasPoint(latitude: 0, longitude: 1)
        let b = AtlasPoint(latitude: 0, longitude: 2)
        XCTAssertEqual(a.distance(to: b), 111195.08, accuracy: 0.1)
        XCTAssertEqual(a.distance(to: b), b.distance(to: a), accuracy: 1e-8)
        XCTAssertEqual(try XCTUnwrap(a.bearing(to: b)), 90, accuracy: 1e-8)
        XCTAssertEqual(try XCTUnwrap(b.bearing(to: a)), 270, accuracy: 1e-8)
        XCTAssertNil(a.bearing(to: a))
        let antipode = AtlasPoint(latitude: 0, longitude: -179)
        XCTAssertNil(a.bearing(to: antipode))
        XCTAssertNil(a.midpoint(to: antipode))
        XCTAssertTrue(a.distance(to: antipode).isFinite)
        let east = AtlasPoint(latitude: 42, longitude: 180)
        let west = AtlasPoint(latitude: 42, longitude: -180)
        XCTAssertEqual(east.distance(to: west), 0)
        XCTAssertEqual(AtlasDirection.sector(337.5), .north)
        XCTAssertEqual(AtlasDirection.sector(-45), .northWest)
        XCTAssertEqual(AtlasDirection.sector(22.5), .northEast)
    }

    func testDateLineBoundsAndMidpoint() throws {
        let a = AtlasPoint(latitude: 5, longitude: 179)
        let b = AtlasPoint(latitude: 5, longitude: -179)
        let bounds = try XCTUnwrap(AtlasBounds([a, b]))
        XCTAssertEqual(bounds.width, 2, accuracy: 1e-8)
        XCTAssertEqual(abs(bounds.center.longitude), 180, accuracy: 1e-8)
        XCTAssertEqual(abs(try XCTUnwrap(a.midpoint(to: b)).longitude), 180, accuracy: 1e-8)
        XCTAssertLessThan(bounds.projected(a).east, bounds.projected(b).east)
        XCTAssertTrue(try XCTUnwrap(AtlasBounds([a])).plotScale(width: 300, height: 100).isFinite)
        XCTAssertNil(AtlasBounds([]))
    }

    func testDistanceAndCoordinatePresentation() {
        XCTAssertEqual(AtlasUnits.miles.meters(1), 1609.344, accuracy: 1e-8)
        XCTAssertEqual(AtlasUnits.kilometers.displayValue(300), 0.3, accuracy: 1e-8)
        XCTAssertEqual(AtlasUnits.kilometers.label(5), "5 m")
        let point = AtlasPoint(latitude: -12.999999, longitude: -91.5)
        XCTAssertEqual(AtlasCoordinateStyle.dms.format(point), "13° 0′ 0″ S, 91° 30′ 0″ W")
    }

    func testScopeDirectionRadiusAndOriginalUse() throws {
        let index = sample()
        let origin = try XCTUnwrap(index.pin("a"))
        let membership = AtlasMembership(saved: ["a", "b", "c"], noted: ["c"], route: ["b", "local-d"])
        var query = AtlasQuery(text: "assembly", scope: .saved, radius: 150_000, direction: .east)
        XCTAssertEqual(index.results(query, from: origin, membership: membership).map(\.id), ["b"])
        query.direction = nil
        query.activeYear = 1959
        XCTAssertEqual(index.results(query, from: origin, membership: membership).map(\.id), ["a", "b"])
        query.activeYear = 1960
        XCTAssertTrue(index.results(query, from: origin, membership: membership).isEmpty)
        query.clearRules()
        XCTAssertEqual(query.text, "assembly")
        XCTAssertEqual(query.activeCount(), 0)
        query.scope = .route
        XCTAssertEqual(index.results(query, from: origin, membership: membership).map(\.id), ["b", "local-d"])
        query.scope = .noted
        XCTAssertEqual(index.results(query, from: origin, membership: membership).map(\.id), ["c"])
        query.scope = .own
        XCTAssertEqual(index.results(query, from: origin, membership: membership).map(\.id), ["local-d"])
    }

    func testPlaceGroupsSeparateCitiesWithTheSameName() throws {
        let index = sample()
        let origin = try XCTUnwrap(index.pin("a"))
        var query = AtlasQuery()
        let matches = index.results(query, from: origin, membership: AtlasMembership())
        let groups = AtlasGrouping.city.groups(matches)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups.first?.name, "Village, A")
        query.focus(try XCTUnwrap(groups.first))
        XCTAssertEqual(index.results(query, from: origin, membership: AtlasMembership()).map(\.id), ["a", "b"])
        query.selectRegion("B")
        XCTAssertNil(query.city)
        XCTAssertEqual(index.cities(in: query.region), ["Village, B"])
    }

    func testPlanEditingAndUndoDoNotRestoreRemovedSites() {
        let planner = AtlasPlanner()
        planner.edit { $0.append(["a", "b", "b", "c"]) }
        planner.move("a", to: 2)
        XCTAssertEqual(planner.current.ids, ["b", "c", "a"])
        planner.undo()
        XCTAssertEqual(planner.current.ids, ["a", "b", "c"])
        planner.reconcile(["a", "c"])
        planner.redo()
        XCTAssertEqual(planner.current.ids, ["c", "a"])
        planner.clear()
        planner.undo()
        planner.toggle("c")
        XCTAssertFalse(planner.canRedo)
        XCTAssertEqual(planner.current.ids, ["a"])
    }

    func testCapacityAndRoundTripConsistency() {
        var plan = AtlasPlan()
        plan.append((0...AtlasPlan.maximum).map(String.init))
        XCTAssertEqual(plan.ids.count, AtlasPlan.maximum)
        XCTAssertFalse(plan.canToggle("extra"))
        plan.toggle("extra")
        XCTAssertFalse(plan.contains("extra"))
        plan.roundTrip = true
        plan.reconcile(["1"])
        XCTAssertFalse(plan.roundTrip)
        plan.move("1", to: -1)
        XCTAssertEqual(plan.ids, ["1"])
    }

    func testRouteLegTotalsAndNearestOrdering() throws {
        let index = sample()
        let stops = index.ordered(["a", "c", "b"])
        let route = AtlasItinerary(stops: stops, roundTrip: false)
        XCTAssertEqual(route.shorterOrder(), ["a", "b", "c"])
        XCTAssertEqual(route.legs.count, 2)
        XCTAssertEqual(route.total(), 5 * 111195.08, accuracy: 1)
        let closed = AtlasItinerary(stops: stops, roundTrip: true)
        XCTAssertEqual(closed.total(), 6 * 111195.08, accuracy: 1)
        XCTAssertEqual(closed.legs.last?.end.id, "a")
        XCTAssertNil(closed.shorterOrder())
        let saved = closed.folder(name: "  Loop  ")
        XCTAssertEqual(saved.name, "Loop")
        XCTAssertEqual(saved.ids, ["a", "c", "b"])
        XCTAssertEqual(AtlasSource.folder(saved).additions(in: index, excluding: ["c"]).map(\.id), ["a", "b"])
    }

    func testDistanceTableKeepsOriginalStopNumbers() throws {
        let table = AtlasDistances(stops: sample().ordered(["c", "a", "b"]))
        let center = try XCTUnwrap(table.mostCentral())
        XCTAssertEqual(center.id, "b")
        XCTAssertEqual(table.neighbors(center).map(\.id), ["a", "c"])
        XCTAssertEqual(table.rank(center), 3)
        XCTAssertEqual(table.reference("unknown")?.id, "c")
        XCTAssertTrue(table.share(center, units: .miles).contains("2. a"))
    }

    func testGeoJSONUsesLongitudeFirstAndSplitsDateLine() throws {
        let index = AtlasIndex(sites: [site("first", 10, 179), site("second", 20, -179)])
        let route = AtlasItinerary(stops: index.pins, roundTrip: false)
        let data = try AtlasFileFormat.geoJSON.data(route, units: .miles)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let features = try XCTUnwrap(json["features"] as? [[String: Any]])
        XCTAssertEqual(features.count, 3)
        let point = try XCTUnwrap(features.first?["geometry"] as? [String: Any])
        XCTAssertEqual(point["coordinates"] as? [Double], [179, 10])
        let line = try XCTUnwrap(features.last?["geometry"] as? [String: Any])
        XCTAssertEqual(line["type"] as? String, "MultiLineString")
        let halves = try XCTUnwrap(line["coordinates"] as? [[[Double]]])
        XCTAssertEqual(halves, [[[179, 10], [180, 15]], [[-180, 15], [-179, 20]]])
    }

    func testGPXEscapesPersonalTextAndClosesRoute() throws {
        let sites = [site("local-A&B <1>\u{1}", 15, 20), site("B", 2, 3)]
        let route = AtlasItinerary(stops: sites.compactMap(AtlasPin.init), roundTrip: true)
        let data = try AtlasFileFormat.gpx.data(route, units: .kilometers)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("local-A&amp;B &lt;1&gt;"))
        XCTAssertFalse(text.contains("\u{1}"))
        XCTAssertEqual(text.components(separatedBy: "<rtept ").count - 1, 3)
        XCTAssertTrue(XMLParser(data: data).parse())
        let empty = AtlasItinerary(stops: [], roundTrip: true)
        XCTAssertThrowsError(try AtlasFileFormat.geoJSON.data(empty, units: .miles))
    }
}
