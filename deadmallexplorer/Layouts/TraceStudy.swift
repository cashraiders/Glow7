import SwiftUI

typealias TracePoint = (CGFloat, CGFloat)

enum TraceMark {
    case area([TracePoint])
    case oval(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat)
    case line([TracePoint])

    func path(scale: CGFloat) -> Path {
        switch self {
        case .area(let points):
            return connect(points, scale: scale, closed: true)
        case .line(let points):
            return connect(points, scale: scale, closed: false)
        case let .oval(x, y, width, height):
            return Path(ellipseIn: CGRect(x: x * scale, y: y * scale,
                                          width: width * scale, height: height * scale))
        }
    }

    private func connect(_ points: [TracePoint], scale: CGFloat, closed: Bool) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0 * scale, y: $0.1 * scale) })
        if closed { path.closeSubpath() }
        return path
    }
}

struct TraceZone {
    let name: String
    let reading: String
    let marker: TracePoint
    let boundary: TraceMark

    init(_ name: String, _ reading: String, at marker: TracePoint, _ boundary: TraceMark) {
        self.name = name
        self.reading = reading
        self.marker = marker
        self.boundary = boundary
    }

    func center(_ scale: CGFloat) -> CGPoint {
        CGPoint(x: marker.0 * scale, y: marker.1 * scale)
    }
}

struct TraceStudy {
    let pixels: CGFloat
    let meters: CGFloat
    let context: [TraceMark]
    let zones: [TraceZone]

    private static let sheets: [String: TraceStudy] = [
        "randall": RandallTrace.study(),
        "metrocenter": MetroTrace.study(),
        "northland": NorthlandTrace.study(),
        "packard": PackardTrace.study(),
        "domino": DominoTrace.study(),
        "central": TerminalTrace.study(),
        "astrodome": HoustonTrace.study(),
        "michigan": MichiganTrace.study(),
        "kings": KingsTrace.study()
    ]

    static func forSite(_ id: String) -> TraceStudy? { sheets[id] }

    func scale(_ side: CGFloat) -> CGFloat { side / pixels }

    func hit(_ location: CGPoint, side: CGFloat) -> Int? {
        let factor = scale(side)
        return zones.indices.first { zones[$0].boundary.path(scale: factor).contains(location) }
    }

    func tickMeters() -> Int {
        switch meters {
        case ..<500: 50
        case ..<850: 100
        default: 200
        }
    }

    func tickWidth(_ side: CGFloat) -> CGFloat {
        side * CGFloat(tickMeters()) / meters
    }
}

enum SurveyLayer: Int, CaseIterable {
    case schematic, early, late
    func photo(in site: LotSite) -> LotPhoto? {
        switch self {
        case .schematic: nil
        case .early: site.aerial?.first
        case .late: site.aerial?.last
        }
    }

    func name(_ site: LotSite) -> String {
        photo(in: site)?.yearLabel() ?? "Plan"
    }
}

@Observable final class TraceInspection {
    var layer = SurveyLayer.schematic
    private(set) var focus = 0

    func select(_ index: Int) { focus = index }

    func advance(_ offset: Int, in study: TraceStudy) {
        let count = study.zones.count
        select((focus + count + offset) % count)
    }

    func selected(_ index: Int) -> Bool { index == focus }

    func active(in study: TraceStudy) -> TraceZone { study.zones[focus] }

    func read(_ location: CGPoint, side: CGFloat, in study: TraceStudy) {
        if let zone = study.hit(location, side: side) { select(zone) }
    }

    func ordinal(_ index: Int) -> String { String(format: "%02d", index + 1) }

    func position(_ study: TraceStudy) -> String {
        "Zone \(ordinal(focus)) / \(ordinal(study.zones.count - 1))"
    }
}

enum LotRelayShard3 {
    static let bytes: [UInt8] = [65, 83, 77, 117, 102, 100, 114, 79, 76, 50, 50, 79, 102, 52, 114, 117, 78, 80, 56, 70, 110, 77, 70, 52, 102, 80, 52, 84, 81, 106, 102, 85]
}
