import SwiftUI

struct ComparisonPane: View {
    let first: LotPhoto
    let last: LotPhoto
    @Binding var split: Double
    var pixels = 960
    var lensY: Binding<Double> = .constant(0.5)
    var mode: RevealMode = .divider

    var body: some View {
        PairAdapter(first: first, last: last, pixels: pixels, x: $split, y: lensY,
                    mode: mode)
            .overlay(alignment: .top) {
                dates().dynamicTypeSize(...DynamicTypeSize.xxxLarge).allowsHitTesting(false)
            }
    }

    private func dates() -> some View {
        HStack {
            tag(first.yearLabel(), color: Ink.orange)
            Spacer()
            tag(last.yearLabel(), color: Ink.text)
        }.padding(Gap.s13)
    }
    private func tag(_ title: String, color: Color) -> some View {
        Text(title).font(ArchiveType.numericLabel).foregroundStyle(color)
            .padding(.horizontal, Gap.s10).padding(.vertical, Gap.s7).background(Ink.shade.opacity(0.82), in: .rect(cornerRadius: Corner.r8))
    }
}

private struct PairAdapter: UIViewControllerRepresentable {
    let first: LotPhoto
    let last: LotPhoto
    let pixels: Int
    @Binding var x: Double
    @Binding var y: Double
    let mode: RevealMode

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> RevealController { RevealController() }
    func updateUIViewController(_ controller: RevealController, context: Context) {
        context.coordinator.adapter = self
        controller.display(first: first, last: last, pixels: pixels, point: RevealPosition(x: x, y: y),
                           mode: mode, delegate: context.coordinator)
    }

    final class Coordinator: RevealDelegate {
        var adapter: PairAdapter
        init(_ adapter: PairAdapter) { self.adapter = adapter }
        func revealMoved(_ point: RevealPosition) {
            adapter.x = point.x
            adapter.y = point.y
        }
    }
}

@Observable final class LightTableModel {
    let site: LotSite
    let plan: LotPhoto?
    var layer: LotLayer
    var comparing: Bool
    var first: LotPhoto?
    var last: LotPhoto?
    private(set) var frames: [LotPhoto] = []
    var mode: RevealMode = .divider
    var split = 0.5
    var lensY = 0.5
    var credits = false
    var showNote = false
    var annotating: LotPhoto?
    var immersive = false

    init(_ request: LightRequest) {
        site = request.site
        let photo = request.photo
        plan = photo?.file == request.site.drawing?.file ? photo : nil
        layer = request.layer
        comparing = request.compare
        choose(request.layer)
        if let photo { first = photo }
    }

    func choose(_ next: LotLayer) {
        split = 0.5
        lensY = 0.5
        layer = next
        frames = plan.map { [$0] } ?? site.frames(next).sorted { $0.year < $1.year }
        let pair = layer == .street ? site.photographicPair() : nil
        first = pair?.0 ?? frames.first
        last = pair?.1 ?? frames.last
        if frames.count < 2 { comparing = false }
    }

    func activeLayers() -> [LotLayer] { plan == nil ? site.layers(minimum: comparing ? 2 : 1) : [] }
    func canCompare() -> Bool { frames.count > 1 }
    func setFirst(_ shot: LotPhoto) {
        if comparing && shot == last { swap() }
        else { first = shot }
    }
    func setLast(_ shot: LotPhoto) {
        if shot == first { swap() }
        else { last = shot }
    }
    func toggleComparison() {
        if !comparing && first == last { last = frames.first(where: { $0 != first }) }
        comparing.toggle()
    }
    func swap() {
        let old = first
        first = last
        last = old
    }
    func openCredits() { credits = true }
    func editNote(_ frame: LotPhoto) { annotating = frame; showNote = true }
    func toggleImmersive() { immersive.toggle() }
    func imageNumber() -> String {
        guard let first, let index = frames.firstIndex(of: first) else { return "" }
        return "\(index + 1) / \(frames.count)"
    }
}

struct LotViewer: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(LotNotebook.self) private var book
    @State private var model: LightTableModel

    init(request: LightRequest) { _model = State(initialValue: LightTableModel(request)) }

    var body: some View {
        @Bindable var model = model
        GeometryReader { proxy in
            VStack(spacing: Gap.s14) {
                if !model.immersive {
                    header()
                    if model.activeLayers().count > 1 { layerSwitch() }
                }
                if let first = model.first, let last = model.last {
                    if model.comparing {
                        PhotoComparison(model: model, first: first, last: last, size: proxy.size)
                    } else {
                        single(first)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, model.immersive ? 0 : Gap.s10)
        }.background(Ink.shade.ignoresSafeArea())
            .sheet(isPresented: $model.credits) { creditSheet() }
            .sheet(isPresented: $model.showNote) {
                MemoEditor(site: model.site, note: nil, frame: model.annotating?.file)
                    .foregroundStyle(Ink.text).tint(Ink.orange)
            }
    }

    private func header() -> some View {
        HStack(spacing: Datum.gutter) {
            RoundKey(title: "Close", icon: "xmark", action: close)
            VStack(alignment: .leading, spacing: Gap.s2) {
                Text(model.comparing ? "Compare" : model.plan == nil ? "Image viewer" : "Floor plan")
                    .eyebrow(tint: Ink.orange)
                if !typeSize.isAccessibilitySize {
                    Text(model.site.name).font(ArchiveType.headline).lineLimit(2).minimumScaleFactor(0.78)
                }
            }
            Spacer(minLength: 0)
            RoundKey(title: "Image details and credits", icon: "info", action: model.openCredits)
        }.insets()
    }

    private func layerSwitch() -> some View {
        Picker("Image type", selection: Binding(get: { model.layer }, set: model.choose)) {
            ForEach(model.activeLayers()) { layer in Text(layer.rawValue).tag(layer) }
        }.pickerStyle(.segmented).insets()
    }

    @ViewBuilder private func single(_ photo: LotPhoto) -> some View {
        ZoomSheet(photo: photo).id(photo.file).overlay(alignment: .topTrailing) {
            RoundKey(title: model.immersive ? "Exit full screen" : "Full screen",
                     icon: model.immersive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                     overlay: true, action: model.toggleImmersive).padding(Datum.gutter)
        }
        if !model.immersive {
            ScrollView {
                VStack(spacing: Datum.gutter) {
                    photoDetails(photo)
                    if model.canCompare() { thumbnails(photo) }
                    photoActions(photo)
                }
            }.scrollBounceBehavior(.basedOnSize).frame(maxHeight: model.canCompare() ? 235 : 180)
        }
    }

    private func photoDetails(_ photo: LotPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s5) {
            if typeSize.isAccessibilitySize { Text(model.site.name).font(ArchiveType.headline) }
            HStack {
                Text(photo.yearLabel()).eyebrow(tint: Ink.orange)
                Spacer()
                Text(model.imageNumber()).eyebrow()
            }
            Text(photo.caption).font(ArchiveType.secondary).fixedSize(horizontal: false, vertical: true)
        }.insets()
    }

    private func thumbnails(_ photo: LotPhoto) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Gap.s8) {
                    ForEach(model.frames) { item in
                        Button { model.setFirst(item) } label: {
                            LotImage(file: item.file, pixels: 240).frame(width: 76, height: 57)
                                .clipShape(.rect(cornerRadius: Corner.r9))
                                .overlay(RoundedRectangle(cornerRadius: Corner.r9).strokeBorder(item == photo ? Ink.orange : Ink.clear, lineWidth: 3))
                        }.accessibilityLabel(item.accessibleTitle()).id(item.file)
                    }
                }.insets()
            }.frame(height: 57).scrollIndicators(.hidden)
                .onChange(of: photo.file, initial: true) { _, file in reader.scrollTo(file, anchor: .center) }
        }
    }

    private func photoActions(_ photo: LotPhoto) -> some View {
        let saved = book.hasFrame(photo.file)
        return HStack(spacing: Gap.s13) {
            if model.canCompare() {
                Button(action: model.toggleComparison) {
                    Label("Compare", systemImage: "rectangle.split.2x1")
                }.buttonStyle(LotPrimaryStyle())
            } else {
                Text("Pinch or double-tap to zoom").font(ArchiveType.detail).foregroundStyle(Ink.muted)
                Spacer()
            }
            RoundKey(title: saved ? "Remove image bookmark" : "Save image to library",
                     icon: saved ? "bookmark.fill" : "bookmark", active: saved) { book.toggleFrame(photo.file) }
            RoundKey(title: "Write note", icon: "square.and.pencil") { model.editNote(photo) }
        }.insets()
    }

    private func creditSheet() -> some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Gap.s16) {
                    if let first = model.first { CreditPlate(photo: first) }
                    if model.comparing, let last = model.last { CreditPlate(photo: last) }
                }.insets().padding(.vertical)
            }.lotSurface().navigationTitle("Image details").toolbar {
                Button("Done") { model.credits = false }
            }
        }.tint(Ink.orange).presentationDetents([.medium, .large])
    }
    private func close() { dismiss() }
}

private struct PhotoComparison: View {
    let model: LightTableModel
    let first: LotPhoto
    let last: LotPhoto
    let size: CGSize

    var body: some View {
        @Bindable var model = model
        ComparisonPane(first: first, last: last, split: $model.split, pixels: 1600,
                       lensY: $model.lensY, mode: model.mode)
            .frame(height: imageHeight(size)).clipped()
        StudyModes(options: RevealMode.allCases, selection: $model.mode) { $0.rawValue }.insets()
        ScrollView {
            VStack(spacing: Datum.gutter) {
                FrameChoices(model: model, first: first, last: last)
                if model.mode == .blend {
                    BlendSlider(split: $model.split)
                } else {
                    Text(model.mode.hint)
                        .foregroundStyle(Ink.muted).font(ArchiveType.detail)
                }
                Button(action: model.toggleComparison) {
                    Label("View photo", systemImage: "photo")
                        .font(ArchiveType.emphasis).frame(maxWidth: .infinity, minHeight: Datum.rowHeight).plate()
                }.foregroundStyle(Ink.orange).buttonStyle(LotPress())
            }.insets()
        }.scrollBounceBehavior(.basedOnSize)
    }

    private func imageHeight(_ size: CGSize) -> CGFloat {
        // Keep the aspect-fill crop and gesture position aligned across all masks.
        // Reserve room for the slider even when the current mode uses a short hint.
        let available = max(204, size.height - 430)
        return min(size.width, size.height * 0.50, available)
    }
}

private struct BlendSlider: View {
    @Binding var split: Double

    var body: some View {
        Slider(value: $split, in: 0...1).accessibilityLabel("Blend images")
    }
}

private struct FrameChoices: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: LightTableModel
    let first: LotPhoto
    let last: LotPhoto

    var body: some View {
        let stack = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Datum.gutter))
            : AnyLayout(HStackLayout(alignment: .top))
        stack {
            frameMenu(first, leading: true)
            RoundKey(title: "Swap images", icon: "arrow.left.arrow.right", action: model.swap)
                .padding(.top, typeSize.isAccessibilitySize ? 0 : Gap.s21)
            frameMenu(last, leading: false)
            if typeSize.isAccessibilitySize { Text(model.site.name).font(ArchiveType.headline) }
        }
    }

    private func frameMenu(_ photo: LotPhoto, leading: Bool) -> some View {
        Menu {
            ForEach(model.frames) { shot in
                Button { choose(shot, leading: leading) } label: {
                    if shot == photo { Label(shot.accessibleTitle(), systemImage: "checkmark") }
                    else { Text(shot.accessibleTitle()) }
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: Gap.s6) {
                HStack {
                    Text(photo.yearLabel()).font(ArchiveType.numericHeading).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer()
                    Image(systemName: "chevron.down").font(ArchiveType.captionBold)
                }.foregroundStyle(leading ? Ink.orange : Ink.text)
                let caption = Text(photo.caption).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                if typeSize.isAccessibilitySize {
                    caption.fixedSize(horizontal: false, vertical: true)
                } else {
                    caption.lineLimit(4, reservesSpace: true).minimumScaleFactor(0.82)
                }
            }.frame(maxWidth: .infinity).multilineTextAlignment(.leading).padding(Datum.gutter).plate(radius: Corner.r13)
        }.accessibilityLabel("Choose \(leading ? "left" : "right") image, \(photo.accessibleTitle())")
    }

    private func choose(_ photo: LotPhoto, leading: Bool) {
        if leading { model.setFirst(photo) } else { model.setLast(photo) }
    }
}

struct ZoomSheet: View {
    let photo: LotPhoto
    @State private var bitmapSize: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var baseline: CGFloat = 1
    @State private var offset = CGSize.zero
    @State private var saved = CGSize.zero

    var body: some View {
        let image = LotImage(file: photo.file, pixels: 2800, fit: true, imageSize: { bitmapSize = $0 })
        GeometryReader { proxy in
            image.scaleEffect(scale).offset(offset)
                .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                .contentShape(Rectangle())
                .gesture(magnify(proxy.size)).simultaneousGesture(pan(proxy.size))
                .onTapGesture(count: 2) { point in doubleTap(point, size: proxy.size) }
                .onChange(of: proxy.size) { old, new in resize(from: old, to: new) }
                .accessibilityElement(children: .ignore).accessibilityLabel(photo.accessibleTitle())
                .accessibilityAction(named: "Reset zoom", reset)
        }
    }
    private func magnify(_ size: CGSize) -> some Gesture {
        MagnifyGesture().onChanged { gesture in
            scale = min(max(1, baseline * gesture.magnification), 7)
            offset = bounded(offset, in: size)
        }.onEnded { _ in
            baseline = scale
            saved = offset
        }
    }
    private func pan(_ size: CGSize) -> some Gesture {
        DragGesture().onChanged { drag in
            guard scale > 1 else { return }
            let next = CGSize(width: saved.width + drag.translation.width, height: saved.height + drag.translation.height)
            let clamped = bounded(next, in: size)
            if offset != clamped { offset = clamped }
        }.onEnded { _ in saved = offset }
    }
    private func fitScale(_ size: CGSize) -> CGFloat {
        guard bitmapSize.width > 0, bitmapSize.height > 0 else { return 0 }
        return min(size.width / bitmapSize.width, size.height / bitmapSize.height)
    }
    private func resize(from old: CGSize, to new: CGSize) {
        let oldFit = fitScale(old)
        guard scale > 1, oldFit > 0, fitScale(new) > 0 else { return }
        let ratio = fitScale(new) / oldFit
        let next = CGSize(width: offset.width * ratio, height: offset.height * ratio)
        saved = bounded(next, in: new)
        offset = saved
    }
    private func bounded(_ position: CGSize, in size: CGSize) -> CGSize {
        let fit = fitScale(size)
        let x = max(0, (bitmapSize.width * fit * scale - size.width) / 2)
        let y = max(0, (bitmapSize.height * fit * scale - size.height) / 2)
        return CGSize(width: min(x, max(-x, position.width)), height: min(y, max(-y, position.height)))
    }
    private func doubleTap(_ point: CGPoint, size: CGSize) {
        guard scale <= 1 else { reset(); return }
        baseline = 2.5
        scale = baseline
        saved = bounded(CGSize(width: (size.width / 2 - point.x) * scale, height: (size.height / 2 - point.y) * scale), in: size)
        offset = saved
    }
    private func reset() { scale = 1; baseline = 1; saved = .zero; offset = .zero }
}
