import CoreGraphics
import Foundation

/// Estimates for the drawn boundary, not the physical building or its floor area.
/// Distance uses the catalog's square crop width. Coordinates remain in source pixels
/// until rendering so switching between aerial photographs doesn't move the trace.
struct FootprintMetrics {
    let squareMeters: CGFloat
    let spanMeters: CGFloat
    let start: CGPoint
    let end: CGPoint

    init?(_ mark: TraceMark, study: TraceStudy) {
        guard study.meters.isFinite, study.meters > 0, study.pixels.isFinite, study.pixels > 0 else { return nil }
        let ratio = study.meters / study.pixels
        let area: CGFloat
        let ends: (CGPoint, CGPoint)
        switch mark {
        case .area(let corners):
            let points = corners.map { CGPoint(x: $0.0, y: $0.1) }
            guard points.count >= 3, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return nil }
            var cross: CGFloat = 0
            var previous = points[points.count - 1]
            for point in points {
                cross += previous.x * point.y - previous.y * point.x
                previous = point
            }
            area = abs(cross / 2)
            ends = Self.extremes(points)
        case let .oval(x, y, w, h):
            guard w > 0, h > 0 else { return nil }
            area = .pi * w * h / 4
            if w > h {
                ends = (CGPoint(x: x, y: y+h/2), CGPoint(x: x+w, y: y+h/2))
            } else {
                ends = (CGPoint(x: x+w/2, y: y), CGPoint(x: x+w/2, y: y+h))
            }
        case .line:
            return nil
        }
        let meters = hypot(ends.1.x - ends.0.x, ends.1.y - ends.0.y) * ratio
        let footprint = area * ratio * ratio
        guard footprint.isFinite, footprint > 0, meters.isFinite, meters > 0 else { return nil }
        start = ends.0
        end = ends.1
        squareMeters = footprint
        spanMeters = meters
    }

    /// The diameter of a simple polygon is a pair of vertices. These hand-traced
    /// outlines have only a few corners, so searching every pair is inexpensive.
    private static func extremes(_ points: [CGPoint]) -> (CGPoint, CGPoint) {
        var longest: CGFloat = 0
        var result = (points[0], points[0])
        for (index, a) in points.enumerated() {
            for b in points.dropFirst(index + 1) {
                let d = hypot(a.x-b.x, a.y-b.y)
                if d > longest {
                    longest = d
                    result = (a,b)
                }
            }
        }
        return result
    }

    func guide(scale: CGFloat) -> (CGPoint, CGPoint) {
        let transform = CGAffineTransform(scaleX: scale, y: scale)
        return (start.applying(transform), end.applying(transform))
    }

    /// The trace is an interpretation. Reporting more than two significant digits
    /// would suggest survey accuracy, especially for the largest zones.
    var summary: String {
        let format = FloatingPointFormatStyle<Double>.number.precision(.significantDigits(1...2))
        return "≈ \(Double(squareMeters).formatted(format)) m²  ·  \(Double(spanMeters).formatted(format)) m span"
    }
}
