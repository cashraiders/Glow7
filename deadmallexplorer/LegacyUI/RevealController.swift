import SwiftUI
import UIKit

@MainActor protocol RevealDelegate: AnyObject {
    func revealMoved(_ point: RevealPosition)
}

/// Reuses full-size image layers during a drag. Only the leading layer's mask
/// changes, keeping both aspect-fill crops registered even when the divider is at 0.
final class RevealSurface: UIView {
    private typealias Style = Datum.Reveal
    weak var delegate: RevealDelegate?
    private let front = UIImageView()
    private let back = UIImageView()
    private let maskShape = CAShapeLayer()
    private let edge = CAShapeLayer()
    private let handle = UIImageView(image: UIImage(systemName: "arrow.left.and.right"))
    private let message = UILabel()
    private let spinner = UIActivityIndicatorView(style: Style.spinnerStyle)
    private(set) var point = RevealPosition()
    private(set) var mode: RevealMode = .divider

    init() {
        super.init(frame: .zero)
        backgroundColor = Style.background
        clipsToBounds = true
        for image in [back, front] {
            image.contentMode = .scaleAspectFill
            image.clipsToBounds = true
            addSubview(image)
        }
        front.layer.mask = maskShape
        edge.fillColor = nil
        edge.strokeColor = Style.foreground.cgColor
        edge.lineWidth = Style.ruleWidth
        edge.shadowColor = Style.shadowColor
        edge.shadowRadius = Style.shadowRadius
        edge.shadowOpacity = Style.shadowOpacity
        edge.shadowOffset = Style.shadowOffset
        layer.addSublayer(edge)
        handle.contentMode = .center
        handle.tintColor = Style.handleTint
        handle.backgroundColor = Style.handleFill
        handle.layer.cornerRadius = Style.handleRadius
        handle.layer.borderWidth = Style.ruleWidth
        handle.layer.borderColor = Style.foreground.cgColor
        addSubview(handle)
        message.textColor = Style.foreground
        message.textAlignment = .center
        message.font = .preferredFont(forTextStyle: Style.messageStyle)
        message.adjustsFontForContentSizeCategory = true
        message.numberOfLines = 0
        addSubview(message)
        addSubview(spinner)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(moveReveal(_:))))
        let pan = UIPanGestureRecognizer(target: self, action: #selector(moveReveal(_:)))
        pan.maximumNumberOfTouches = 1
        addGestureRecognizer(pan)
        isAccessibilityElement = true
        accessibilityIdentifier = "compare.surface"
        accessibilityTraits = [.adjustable, .image]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func waitForPair() {
        front.image = nil
        back.image = nil
        message.text = nil
        spinner.startAnimating()
    }

    func show(_ first: CGImage?, _ last: CGImage?) {
        spinner.stopAnimating()
        guard let first, let last else {
            message.text = "One of these images is unavailable. Choose a different pair."
            accessibilityValue = message.text
            setNeedsLayout()
            return
        }
        front.image = UIImage(cgImage: first)
        back.image = UIImage(cgImage: last)
        setNeedsLayout()
    }

    func render(_ position: RevealPosition, mode: RevealMode) {
        self.mode = mode
        point = position
        accessibilityHint = mode.hint
        let horizontal = Int((point.x * 100).rounded())
        accessibilityValue = message.text ?? (mode == .lens
            ? "Across \(horizontal) percent, down \(Int((point.y * 100).rounded())) percent"
            : "\(horizontal) percent")
        accessibilityCustomActions = mode == .lens ? [
            UIAccessibilityCustomAction(name: "Move up") { [weak self] _ in self?.adjust(dy: -Style.adjustment); return true },
            UIAccessibilityCustomAction(name: "Move down") { [weak self] _ in self?.adjust(dy: Style.adjustment); return true }
        ] : nil
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
        message.frame = bounds.insetBy(dx: Datum.inset, dy: Datum.inset)
        front.frame = bounds
        back.frame = bounds
        let path = point.mask(in: bounds.size, mode: mode)
        let x = point.x * bounds.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        maskShape.frame = bounds
        maskShape.path = path
        front.alpha = mode == .blend ? point.x : 1
        edge.frame = bounds
        edge.isHidden = mode == .blend || front.image == nil
        if mode == .lens {
            edge.path = path
        } else {
            let line = CGMutablePath()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: bounds.height))
            edge.path = line
        }
        handle.isHidden = mode != .divider || front.image == nil
        let side = Datum.minimumTarget
        handle.frame = CGRect(x: max(0, min(x - side / 2, bounds.width - side)), y: bounds.midY - side / 2,
                              width: side, height: side)
        CATransaction.commit()
    }

    @objc private func moveReveal(_ recognizer: UIGestureRecognizer) {
        guard [.began, .changed, .ended].contains(recognizer.state) else { return }
        let next = point.moved(to: recognizer.location(in: self), in: bounds.size, mode: mode)
        if next != point { delegate?.revealMoved(next) }
    }

    override func accessibilityIncrement() { adjust(dx: Style.adjustment) }
    override func accessibilityDecrement() { adjust(dx: -Style.adjustment) }

    private func adjust(dx: Double = 0, dy: Double = 0) {
        delegate?.revealMoved(RevealPosition(x: point.x + dx, y: point.y + dy))
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard mode != .lens, let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: self)
        return abs(velocity.x) >= abs(velocity.y)
    }
}

/// A change of point doesn't trigger another decode. A change of pair cancels
/// the previous request, including when a user swaps the frames rapidly.
final class RevealController: UIViewController {
    private let surface = RevealSurface()
    private var pair: Pair?
    private var decoding: Task<Void, Never>?
    private struct Pair: Equatable {
        let first: String
        let last: String
        let pixels: Int
    }

    override func loadView() { view = surface }

    func display(first: LotPhoto, last: LotPhoto, pixels: Int, point: RevealPosition, mode: RevealMode, delegate: RevealDelegate) {
        loadViewIfNeeded()
        surface.delegate = delegate
        let requested = Pair(first: first.file, last: last.file, pixels: pixels)
        if pair != requested { surface.waitForPair() }
        surface.render(point, mode: mode)
        guard pair != requested else { return }
        pair = requested
        decoding?.cancel()
        surface.accessibilityLabel = "Compare \(first.accessibleTitle()) and \(last.accessibleTitle())"
        decoding = Task { [weak self] in
            let a = await LotDecoder.shared.image(requested.first, pixels: pixels)
            guard !Task.isCancelled else { return }
            let b = await LotDecoder.shared.image(requested.last, pixels: pixels)
            guard !Task.isCancelled, self?.pair == requested else { return }
            self?.surface.show(a, b)
        }
    }

    deinit { decoding?.cancel() }
}
