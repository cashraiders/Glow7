import XCTest
import SwiftUI
@testable import Afterlot

@MainActor final class GraphicsTests: XCTestCase {
    private let study = TraceStudy(pixels: 200, meters: 100, context: [], zones: [])

    func testOutlineAreaIgnoresWindingAndIncludesClosingEdge() throws {
        let vertices: [TracePoint] = [(10, 10), (16, 10), (16, 18), (10, 18)]
        for polygon in [vertices, Array(vertices.reversed())] {
            let metrics = try XCTUnwrap(FootprintMetrics(.area(polygon), study: study))
            XCTAssertEqual(metrics.squareMeters, 12, accuracy: 1e-8)
            XCTAssertEqual(metrics.spanMeters, 5, accuracy: 1e-8)
            let points = metrics.guide(scale: 0.25)
            XCTAssertEqual(hypot(points.0.x - points.1.x, points.0.y - points.1.y), 2.5, accuracy: 1e-8)
        }
    }

    func testEllipseUsesMajorAxis() throws {
        for (w, h) in [(12.0, 20.0), (20.0, 12.0)] {
            let metrics = try XCTUnwrap(FootprintMetrics(.oval(x: 0, y: 0, width: w, height: h), study: study))
            XCTAssertEqual(metrics.squareMeters, 15 * .pi, accuracy: 1e-8)
            XCTAssertEqual(metrics.spanMeters, 10, accuracy: 1e-8)
        }
    }

    func testNoMeasurementForBrokenScaleOrOpenMark() {
        let triangle = TraceMark.area([(0,0), (0,10), (5,10)])
        XCTAssertNil(FootprintMetrics(triangle, study: TraceStudy(pixels: 0, meters: 100, context: [], zones: [])))
        XCTAssertNil(FootprintMetrics(.area([(0,0), (0,5), (0,10)]), study: study))
        XCTAssertNil(FootprintMetrics(.area([(0,0), (.nan,5), (1,10)]), study: study))
        XCTAssertNil(FootprintMetrics(.area([]), study: study))
        XCTAssertNil(FootprintMetrics(.line([(0, 0), (5, 5)]), study: study))
        XCTAssertNil(FootprintMetrics(.oval(x: 0, y: 0, width: -1, height: 20), study: study))
    }

    func testBundledPlansHaveMeasurementsAtAnyDisplayScale() throws {
        for id in ["randall", "metrocenter", "northland", "packard", "domino", "central", "astrodome", "michigan", "kings"] {
            let plan = try XCTUnwrap(TraceStudy.forSite(id))
            for zone in plan.zones {
                let metrics = try XCTUnwrap(FootprintMetrics(zone.boundary, study: plan), "\(id), \(zone.name)")
                XCTAssertLessThan(metrics.squareMeters, plan.meters * plan.meters)
                let small = metrics.guide(scale: plan.scale(320))
                let large = metrics.guide(scale: plan.scale(640))
                XCTAssertEqual(large.0.x, small.0.x * 2, accuracy: 1e-8)
                XCTAssertEqual(large.1.y, small.1.y * 2, accuracy: 1e-8)
            }
        }
    }

    func testZoneHitAndWrapSurviveLayerChange() throws {
        let plan = try XCTUnwrap(TraceStudy.forSite("packard"))
        let inspector = TraceInspection()
        inspector.advance(-1, in: plan)
        XCTAssertEqual(inspector.focus, plan.zones.count - 1)
        inspector.read(CGPoint(x: -10, y: -8), side: 320, in: plan)
        XCTAssertEqual(inspector.focus, plan.zones.count - 1)
        inspector.read(plan.zones[1].center(plan.scale(320)), side: 320, in: plan)
        inspector.layer = .early
        XCTAssertEqual(inspector.active(in: plan).name, "Parallel bays")
    }

    func testMaskAndGestureShareCoordinates() {
        let frame = CGSize(width: 400, height: 200)
        let point = RevealPosition().moved(to: CGPoint(x: 300, y: 10), in: frame, mode: .lens)
        XCTAssertEqual(point, RevealPosition(x: 0.75, y: 0.05))
        let mask = point.mask(in: frame, mode: .lens)
        XCTAssertTrue(mask.contains(CGPoint(x: 300, y: 10)))
        XCTAssertFalse(mask.contains(CGPoint(x: 300, y: 110)))
        XCTAssertEqual(point.mask(in: frame, mode: .divider).boundingBox.width, 300)
        XCTAssertEqual(point.mask(in: frame, mode: .blend).boundingBox.size, frame)
        let mixed = point.moved(to: CGPoint(x: 200, y: 50), in: frame, mode: .blend)
        XCTAssertEqual(mixed, RevealPosition(x: 0.5, y: 0.05))
    }

    func testGestureBeyondEdgesAndInvalidDimensions() {
        let point = RevealPosition()
        let frame = CGSize(width: 400, height: 200)
        XCTAssertEqual(point.moved(to: CGPoint(x: -12, y: 300), in: frame, mode: .lens), RevealPosition(x: 0, y: 1))
        XCTAssertEqual(point.moved(to: .zero, in: .zero, mode: .divider), point)
        XCTAssertEqual(RevealPosition(x: .infinity, y: .nan), point)
    }

    func testVoiceOverDrivesSameModelThroughWeakDelegate() {
        let surface = RevealSurface()
        let observer = RevealObserver()
        surface.delegate = observer
        surface.render(RevealPosition(x: 0.95), mode: .lens)
        surface.accessibilityIncrement()
        XCTAssertEqual(observer.point.x, 1)
        surface.render(observer.point, mode: .divider)
        surface.accessibilityDecrement()
        XCTAssertEqual(observer.point.x, 0.9)
    }

    func testRenderersReleaseAfterRepeatedPresentation() {
        for _ in 0..<4 {
            weak var comparison: RevealController?
            weak var plan: TraceController?
            autoreleasepool {
                let a = RevealController()
                let b = TraceController(study: PackardTrace.study())
                a.loadViewIfNeeded()
                b.loadViewIfNeeded()
                comparison = a
                plan = b
            }
            XCTAssertNil(comparison)
            XCTAssertNil(plan)
        }
    }
}

@MainActor private final class RevealObserver: RevealDelegate {
    var point = RevealPosition()
    func revealMoved(_ point: RevealPosition) { self.point = point }
}
