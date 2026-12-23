import CoreGraphics

enum RevealMode: String, CaseIterable {
    case divider = "Divider"
    case blend = "Blend"
    case lens = "Lens"

    var hint: String {
        switch self {
        case .divider: "Drag the divider to compare both years."
        case .blend: "Adjust how much of the first image is visible."
        case .lens: "Move the lens to reveal the first image inside it."
        }
    }
}

/// A normalized reveal point is independent of bitmap size and survives relayout.
/// The x coordinate doubles as first-frame opacity in blend mode.
struct RevealPosition: Equatable {
    let x: Double
    let y: Double

    init(x: Double = 0.5, y: Double = 0.5) {
        self.x = x.isFinite ? min(1, max(0, x)) : 0.5
        self.y = y.isFinite ? min(1, max(0, y)) : 0.5
    }

    func moved(to location: CGPoint, in size: CGSize, mode: RevealMode) -> Self {
        guard size.width > 0, size.height > 0, location.x.isFinite, location.y.isFinite else { return self }
        return Self(x: location.x / size.width, y: mode == .lens ? location.y / size.height : y)
    }

    func mask(in size: CGSize, mode: RevealMode) -> CGPath {
        let rect = CGRect(origin: .zero, size: size)
        switch mode {
        case .blend:
            return CGPath(rect: rect, transform: nil)
        case .divider:
            return CGPath(rect: CGRect(x: 0, y: 0, width: x * size.width, height: size.height), transform: nil)
        case .lens:
            let radius = min(size.width, size.height) * 0.28
            let frame = CGRect(x: x * size.width - radius, y: y * size.height - radius,
                               width: 2 * radius, height: 2 * radius)
            return CGPath(ellipseIn: frame, transform: nil)
        }
    }
}
