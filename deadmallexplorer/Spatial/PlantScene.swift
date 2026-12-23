import SwiftUI
import RealityKit
import Combine
import Metal

/// The order is the legend of PackardTrace. Names are stable Xform names in the USDZ.
enum PlantPart: String, CaseIterable, Identifiable {
    case court = "Court", workshops = "Workshops", north = "North", south = "South", bridge = "Bridge"
    var id: String { rawValue }
    var zone: TraceZone { PackardTrace.study().zones[Self.allCases.firstIndex(of: self)!] }
    var title: String { self == .bridge ? "Bridge" : zone.name }
}

/// Spherical orbit around a point in the imported model's Y-up world.
struct PlantLens: Equatable {
    var yaw = Datum.modelYaw
    var pitch = Datum.modelPitch
    var zoom = Datum.modelInitialZoom

    mutating func orbit(dx: CGFloat, dy: CGFloat) {
        let limits = Datum.modelPitchRange
        yaw -= Float(dx) * Datum.modelYawPerPoint
        pitch = min(limits.upperBound, max(limits.lowerBound, pitch + Float(dy) * Datum.modelPitchPerPoint))
    }

    mutating func magnify(_ scale: CGFloat) {
        let limits = Datum.modelZoomRange
        zoom = min(limits.upperBound, max(limits.lowerBound, zoom * Float(scale)))
    }

    func position(around center: SIMD3<Float>) -> SIMD3<Float> {
        let reach = Datum.modelDistance / zoom
        return center + reach * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
    }
}

/// A single source entity survives navigation. Each view owns an independent material hierarchy.
@MainActor final class PlantResource {
    static let shared = PlantResource()
    private var source: Entity?
    private var loading: Task<Entity, Error>?

    func instance() async throws -> Entity {
        if let source { return source.clone(recursive: true) }
        let task = loading ?? Task { @MainActor () throws -> Entity in
            guard let url = Bundle.main.url(forResource: "Packard", withExtension: "usdz") else {
                throw CocoaError(.fileNoSuchFile)
            }
            guard let model = try await Entity.loadAsync(contentsOf: url).values.first(where: { _ in true }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            for part in PlantPart.allCases {
                guard let group = model.findEntity(named: part.rawValue) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                group.generateCollisionShapes(recursive: true)
            }
            return model
        }
        loading = task
        defer { loading = nil }
        let entity = try await task.value
        source = entity
        return entity.clone(recursive: true)
    }

    func release() { source = nil }
}

enum ModelPhase { case preparing, visible, unavailable }

/// Retains the view transform, without holding the render view or its scene alive.
final class PlantCameraState {
    var lens = PlantLens()
    var framedPart: PlantPart?
    var reset = 0

    func frame(_ part: PlantPart?, reset: Int, overview: Bool) {
        guard reset != self.reset || framedPart != part else { return }
        if reset != self.reset { lens = PlantLens() }
        self.reset = reset
        framedPart = part
        if part == nil {
            lens.zoom = Datum.modelInitialZoom
        } else if overview {
            lens.zoom = Datum.overviewSelectionZoom
        } else {
            lens.zoom = part == .bridge ? Datum.bridgeSelectionZoom : Datum.sectionSelectionZoom
        }
    }
}


struct PlantScene: UIViewRepresentable {
    @Binding var part: PlantPart?
    @Binding var phase: ModelPhase
    var bridgePresent: Bool
    var reset: Int
    var reduced: Bool
    var overview: Bool
    let cameraState: PlantCameraState

    func makeCoordinator() -> Driver { Driver(self) }

    func makeUIView(context: Context) -> UIView {
        let holder = UIView()
        context.coordinator.attach(to: holder)
        return holder
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.apply(self)
    }

    static func dismantleUIView(_ uiView: UIView, coordinator: Driver) {
        coordinator.stop()
    }

    @MainActor final class Driver: NSObject, UIGestureRecognizerDelegate {
        private var configuration: PlantScene
        private weak var stage: ARView?
        private let anchor = AnchorEntity(world: .zero)
        private let camera = PerspectiveCamera()
        private var lens: PlantLens {
            get { configuration.cameraState.lens }
            set { configuration.cameraState.lens = newValue }
        }
        private var focus = Datum.modelFocus
        private var nodes = [PlantPart: Entity]()
        private var centers = [PlantPart: SIMD3<Float>]()
        private var originals: [(Entity, ModelComponent)] = []
        private var task: Task<Void, Never>?
        private var activePart: PlantPart?
        private var ready = false

        init(_ configuration: PlantScene) { self.configuration = configuration }

        func attach(to holder: UIView) {
            guard MTLCreateSystemDefaultDevice() != nil else {
                Task { @MainActor in configuration.phase = .unavailable }
                return
            }
            let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.environment.background = .color(Datum.modelBackground)
            view.renderOptions = [.disableMotionBlur, .disableDepthOfField]
            view.isAccessibilityElement = true
            view.accessibilityLabel = "Packard factory model"
            view.accessibilityHint = "Use the section controls to select an area."
            view.accessibilityIdentifier = "plant.model"
            holder.addSubview(view)
            stage = view
            camera.camera.fieldOfViewInDegrees = configuration.overview
                ? Datum.overviewFieldOfViewDegrees : Datum.studyFieldOfViewDegrees
            anchor.addChild(camera)
            let sun = DirectionalLight()
            sun.light.intensity = Datum.modelLight
            sun.look(at: .zero, from: Datum.modelSunPosition, relativeTo: nil)
            anchor.addChild(sun)
            view.scene.addAnchor(anchor)
            let rotate = UIPanGestureRecognizer(target: self, action: #selector(orbit(_:)))
            rotate.maximumNumberOfTouches = 1
            rotate.delegate = self
            view.addGestureRecognizer(rotate)
            view.addGestureRecognizer(UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:))))
            view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(pick(_:))))
            task = Task { [weak self] in
                do {
                    let model = try await PlantResource.shared.instance()
                    guard let self, !Task.isCancelled else { return }
                    self.anchor.addChild(model)
                    for part in PlantPart.allCases { self.nodes[part] = model.findEntity(named: part.rawValue) }
                    self.centers = self.nodes.mapValues { $0.visualBounds(relativeTo: self.anchor).center }
                    self.ready = true
                    self.synchronize(animated: false)
                    self.configuration.phase = .visible
                } catch {
                    if !Task.isCancelled { self?.configuration.phase = .unavailable }
                }
            }
        }

        func apply(_ value: PlantScene) {
            let reset = configuration.reset != value.reset
            let change = activePart != value.part || configuration.bridgePresent != value.bridgePresent
            configuration = value
            guard ready, change || reset else { return }
            synchronize(animated: !value.reduced)
        }

        private func synchronize(animated: Bool) {
            for (entity, original) in originals { entity.components.set(original) }
            originals.removeAll(keepingCapacity: true)
            nodes[.bridge]?.isEnabled = configuration.bridgePresent
            activePart = configuration.part
            configuration.cameraState.frame(activePart, reset: configuration.reset, overview: configuration.overview)
            if let part = activePart, let zone = nodes[part] {
                focus = centers[part] ?? .zero
                if zone.isEnabled { highlight(zone) }
            } else {
                focus = Datum.modelFocus
            }
            stage?.accessibilityValue = activePart?.title ?? "Whole site"
            frame(animated: animated)
        }

        private func highlight(_ entity: Entity) {
            if var component = entity.components[ModelComponent.self] {
                originals.append((entity, component))
                let paint = SimpleMaterial(color: Datum.selectionColor,
                                           roughness: .float(Datum.selectionRoughness),
                                           isMetallic: Datum.selectionIsMetallic)
                component.materials = component.materials.map { material in
                    // Preserve the imported contrast of glass, trusses and roof seams.
                    guard var surface = material as? PhysicallyBasedMaterial else { return paint }
                    surface.emissiveColor = .init(color: Datum.selectionColor)
                    surface.emissiveIntensity = Datum.selectionEmission
                    return surface
                }
                entity.components.set(component)
            }
            for child in entity.children { highlight(child) }
        }

        private func frame(animated: Bool) {
            camera.stopAllAnimations()
            let position = lens.position(around: focus)
            if animated {
                let pose = Entity()
                pose.look(at: focus, from: position, relativeTo: nil)
                camera.move(to: pose.transform, relativeTo: anchor, duration: Datum.cameraDuration, timingFunction: .easeInOut)
            } else {
                camera.look(at: focus, from: position, relativeTo: anchor)
            }
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: stage)
            let direction = speed == .zero ? pan.translation(in: stage) : speed
            return abs(direction.x) > abs(direction.y) || !configuration.overview
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // A vertical movement never starts an overview orbit. For a horizontal one,
            // let the parent scroll recognizer finish its own direction check.
            configuration.overview && other.view is UIScrollView
        }

        @objc private func orbit(_ pan: UIPanGestureRecognizer) {
            let delta = pan.translation(in: stage)
            lens.orbit(dx: delta.x, dy: delta.y)
            pan.setTranslation(.zero, in: stage)
            frame(animated: false)
            if pan.state == .ended {
                let degrees = Int((lens.yaw * 180 / .pi).rounded())
                stage?.accessibilityValue = (activePart?.title ?? "Whole site") + ", angle \(degrees) degrees"
            }
        }

        @objc private func pinch(_ recognizer: UIPinchGestureRecognizer) {
            lens.magnify(recognizer.scale)
            recognizer.scale = 1
            frame(animated: false)
        }

        @objc private func pick(_ tap: UITapGestureRecognizer) {
            guard let stage else { return }
            var hit = stage.entity(at: tap.location(in: stage))
            while let entity = hit {
                if let part = PlantPart(rawValue: entity.name) {
                    configuration.part = part == activePart ? nil : part
                    return
                }
                hit = entity.parent
            }
            configuration.part = nil
        }

        func stop() {
            task?.cancel()
            camera.stopAllAnimations()
            stage?.scene.removeAnchor(anchor)
            stage?.removeFromSuperview()
            originals.removeAll()
            nodes.removeAll()
        }
    }
}
