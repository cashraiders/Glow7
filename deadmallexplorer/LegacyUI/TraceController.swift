import SwiftUI
import UIKit

@MainActor protocol TraceDelegate: AnyObject {
    func didSelect(zone: Int)
}

/// Draws right on top of a normalized square aerial crop. The source remains in
/// LotImage, sharing its cancellation and memory behavior with the rest of the app.
final class TraceCanvas: UIView {
    private typealias Style = Datum.Trace
    private let study: TraceStudy
    private var focus = 0
    private var aerial = false
    private var measuring = false
    private var pins: [UIButton] = []
    weak var delegate: TraceDelegate?

    init(study: TraceStudy) {
        self.study = study
        super.init(frame: .zero)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        let base = Self.disc(active: false)
        let highlighted = Self.disc(active: true)
        for index in study.zones.indices {
            let pin = UIButton(type: .custom)
            pin.tag = index
            pin.setBackgroundImage(base, for: .normal)
            pin.setBackgroundImage(highlighted, for: .selected)
            pin.accessibilityLabel = "Zone \(index+1), \(study.zones[index].name)"
            pin.accessibilityIdentifier = "plan.zone.\(index+1)"
            pin.setTitle(String(format: "%02d", index+1), for: .normal)
            pin.titleLabel?.font = Style.pinFont
            pin.setTitleColor(Style.contrast, for: .normal)
            pin.setTitleColor(Style.base, for: .selected)
            pin.addTarget(self, action: #selector(choose(_:)), for: .touchUpInside)
            addSubview(pin)
            pins.append(pin)
        }
        let tap = UITapGestureRecognizer(target: self, action: #selector(inspect(_:)))
        tap.delegate = self
        addGestureRecognizer(tap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        for pin in pins {
            pin.bounds = CGRect(origin: .zero, size: Style.pinSize)
            pin.center = study.zones[pin.tag].center(study.scale(bounds.width))
        }
    }

    func display(focus: Int, aerial: Bool, measuring: Bool) {
        guard study.zones.indices.contains(focus) else { return }
        self.focus = focus
        self.aerial = aerial
        self.measuring = measuring
        for pin in pins {
            let active = focus == pin.tag
            pin.isSelected = active
            pin.accessibilityValue = active ? study.zones[pin.tag].reading : nil
        }
        setNeedsDisplay()
    }

    private static func disc(active: Bool) -> UIImage {
        UIGraphicsImageRenderer(size: Style.pinSize).image { renderer in
            let context = renderer.cgContext
            context.setFillColor((active ? Style.accent : Style.base).cgColor)
            context.setStrokeColor(active ? Style.selectedRing : Style.blueprint.cgColor)
            context.setLineWidth(active ? Style.emphasisWidth : Style.thinWidth)
            context.fillEllipse(in: Style.pinRing)
            context.strokeEllipse(in: Style.pinRing)
        }
    }

    @objc private func choose(_ button: UIButton) { delegate?.didSelect(zone: button.tag) }
    @objc private func inspect(_ tap: UITapGestureRecognizer) {
        if let index = study.hit(tap.location(in: self), side: bounds.width) {
            delegate?.didSelect(zone: index)
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), study.zones.indices.contains(focus) else { return }
        let scale = study.scale(bounds.width)
        context.setLineJoin(.round)
        if !aerial { drawLandmarks(context, scale: scale) }
        for index in study.zones.indices where index != focus {
            let path = study.zones[index].boundary.path(scale: scale).cgPath
            if !aerial {
                context.addPath(path)
                context.setFillColor(Style.areaFill)
                context.fillPath()
            }
            outline(path, in: context, active: false)
        }
        let boundary = study.zones[focus].boundary
        let path = boundary.path(scale: scale).cgPath
        drawHighlight(path, in: context)
        if measuring, let metrics = FootprintMetrics(boundary, study: study) {
            drawSpan(metrics.guide(scale: scale), in: context)
        }
    }

    private func drawLandmarks(_ context: CGContext, scale: CGFloat) {
        context.saveGState()
        defer { context.restoreGState() }
        for mark in study.context {
            context.addPath(mark.path(scale: scale).cgPath)
            switch mark {
            case .line:
                context.setLineDash(phase: 0, lengths: [])
                context.setStrokeColor(Style.landmarkLine)
                context.strokePath()
            case .area, .oval:
                context.setLineDash(phase: 0, lengths: Style.landmarkDash)
                context.setFillColor(Style.landmarkFill)
                context.setStrokeColor(Style.landmarkBorder)
                context.drawPath(using: .fillStroke)
            }
        }
    }

    private func outline(_ path: CGPath, in context: CGContext, active: Bool) {
        let color = active ? Style.accent : aerial ? Style.contrast : Style.blueprint
        if aerial {
            context.setLineWidth(active ? Style.selectedAerialWidth : Style.aerialWidth)
            context.setStrokeColor(Style.aerialOutline)
            context.addPath(path)
            context.strokePath()
        }
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(active ? Style.emphasisWidth : Style.boundaryWidth)
        context.addPath(path)
        context.strokePath()
    }

    private func drawHighlight(_ path: CGPath, in context: CGContext) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let box = path.boundingBox
        context.setFillColor(aerial ? Style.aerialSelection : Style.planSelection)
        context.fill(box)
        if !aerial {
            context.setLineWidth(Style.thinWidth)
            context.setStrokeColor(Style.hatchColor)
            for x in stride(from: box.minX - box.height, through: box.maxX, by: Style.hatchPitch) {
                context.move(to: CGPoint(x: x, y: box.maxY))
                context.addLine(to: CGPoint(x: x + box.height, y: box.minY))
            }
            context.strokePath()
        }
        context.restoreGState()
        outline(path, in: context, active: true)
    }

    private func drawSpan(_ ends: (CGPoint, CGPoint), in context: CGContext) {
        let points = [ends.0, ends.1]
        context.setLineWidth(Style.spanBackingWidth)
        context.setStrokeColor(Style.base.cgColor)
        context.strokeLineSegments(between: points)
        context.setLineWidth(Style.emphasisWidth)
        context.setLineDash(phase: 0, lengths: Style.spanDash)
        context.setStrokeColor(Style.contrast.cgColor)
        context.strokeLineSegments(between: points)
        context.setLineDash(phase: 0, lengths: [])
        context.setFillColor(Style.base.cgColor)
        for end in points {
            let side = Style.endpointDiameter
            let marker = CGRect(x: end.x - side / 2, y: end.y - side / 2, width: side, height: side)
            context.fillEllipse(in: marker)
            context.strokeEllipse(in: marker)
        }
    }
}

extension TraceCanvas: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view === self
    }
}

final class TraceController: UIViewController {
    private let canvas: TraceCanvas

    init(study: TraceStudy) {
        canvas = TraceCanvas(study: study)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func loadView() { view = canvas }

    func update(delegate: TraceDelegate, focus: Int, aerial: Bool, measuring: Bool) {
        loadViewIfNeeded()
        canvas.delegate = delegate
        canvas.display(focus: focus, aerial: aerial, measuring: measuring)
    }
}
