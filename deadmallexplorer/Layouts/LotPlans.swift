import SwiftUI

struct LotPlans: View {
    @Environment(LotCoordinator.self) private var coordinator
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var inspector = TraceInspection()
    @State private var measuring = false
    @State private var didRestoreSelection = false
    let site: LotSite
    var initialZone: Int? = nil

    static func supports(_ site: LotSite) -> Bool {
        site.drawing != nil || TraceStudy.forSite(site.id) != nil
    }

    var body: some View {
        GeometryReader { available in
            let compact = available.size.height < 580
            let spacing = compact ? Gap.s10 : Gap.s16
            ScrollView {
                VStack(alignment: .leading, spacing: spacing) {
                    if compact {
                        Text(site.name).font(ArchiveType.headline)
                    } else {
                        heading()
                    }
                    if let study = TraceStudy.forSite(site.id) {
                        if site.frames(.aerial).count > 1 { layerSwitch() }
                        TraceBoard(study: study, inspector: inspector,
                                   photo: inspector.layer.photo(in: site), measuring: measuring)
                            .frame(maxWidth: compact ? 302 : .infinity)
                            .frame(maxWidth: .infinity)
                        StudyModes(options: [false, true], selection: $measuring) { $0 ? "Measure" : "History" }
                        reading(study)
                    }
                    if let drawing = site.drawing { drawingButton(drawing) }
                    if let early = site.aerial?.first {
                        provenance(early)
                        actions()
                    }
                }.insets().padding(.vertical, spacing)
            }
        }
        .navigationTitle("Site plans")
        .lotSurface()
        .onAppear {
            guard !didRestoreSelection else { return }
            didRestoreSelection = true
            if let initialZone, let study = TraceStudy.forSite(site.id), study.zones.indices.contains(initialZone) {
                inspector.select(initialZone)
            }
        }
    }

    private func heading() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            Text(site.place()).eyebrow(tint: Ink.orange)
            Text(site.name).font(Datum.heading).tracking(LetterSpacing.heading)
        }
    }

    @ViewBuilder private func layerSwitch() -> some View {
        if typeSize.isAccessibilitySize {
            @Bindable var inspector = inspector
            StudyModes(options: SurveyLayer.allCases, selection: $inspector.layer) { layer in
                layer == .schematic ? "Plan" : "Aerial \(layer.name(site))"
            }
        } else {
            HStack(spacing: Gap.s4) {
                ForEach(SurveyLayer.allCases, id: \.rawValue) { option in
                    layerButton(option)
                }
            }
            .padding(Gap.s4).plate(radius: Datum.primaryRadius)
        }
    }

    private func layerButton(_ option: SurveyLayer) -> some View {
        let active = inspector.layer == option
        return Button {
            inspector.layer = option
        } label: {
            HStack(spacing: Gap.s5) {
                Image(systemName: option == .schematic ? "square.dashed" : "airplane")
                Text(option.name(site))
            }
            .font(ArchiveType.control)
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(active ? Ink.night : Ink.text)
            .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
            .background(active ? Ink.orange : Ink.clear, in: .rect(cornerRadius: Corner.r11))
            .contentShape(Rectangle())
        }.buttonStyle(LotPress())
            .accessibilityLabel(option == .schematic ? "Schematic" : "Aerial view, \(option.name(site))")
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func reading(_ study: TraceStudy) -> some View {
        let zone = inspector.active(in: study)
        let header = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Gap.s8))
            : AnyLayout(HStackLayout(spacing: Gap.s8))
        return VStack(alignment: .leading, spacing: Gap.s10) {
            header {
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(inspector.position(study)).eyebrow(tint: Ink.orange)
                    Text(zone.name).font(ArchiveType.headline)
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                stepButtons(study)
            }
            if measuring, let metrics = FootprintMetrics(zone.boundary, study: study) {
                Text(metrics.summary).font(ArchiveType.numericMeasurement).foregroundStyle(Ink.orange)
                    .accessibilityIdentifier("plan.summary")
                Text("The dashed line spans the two farthest points of the traced zone. Area includes everything inside the outline.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            } else {
                Text(zone.reading).font(ArchiveType.secondary).lineSpacing(Gap.s3)
                    .foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(Gap.s16).plate()
    }

    private func stepButtons(_ study: TraceStudy) -> some View {
        HStack(spacing: Gap.s6) {
            RoundKey(title: "Previous zone", icon: "chevron.left") {
                inspector.advance(-1, in: study)
            }
            RoundKey(title: "Next zone", icon: "chevron.right") {
                inspector.advance(1, in: study)
            }
        }
    }

    private func drawingButton(_ drawing: LotPhoto) -> some View {
        Button {
            coordinator.view(site, .street, drawing)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                LotImage(file: drawing.file, pixels: 840).frame(height: 124).clipped()
                GuideLine(icon: "doc.viewfinder", title: "Original floor plan · \(drawing.yearLabel())",
                          detail: drawing.caption, symbol: "arrow.up.left.and.arrow.down.right")
            }.plate().clipShape(.rect(cornerRadius: Datum.radius))
        }.buttonStyle(LotPress())
    }

    private func provenance(_ early: LotPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s7) {
            Label("Reading the plan", systemImage: "square.2.layers.3d")
                .font(ArchiveType.control)
            Text("Select a number to read its history. The outlines follow the \(early.yearLabel()) aerial image and stay fixed when you switch years. Boundaries and distances are approximate.")
            Text("Source · \(early.author)").foregroundStyle(Ink.muted)
        }.font(ArchiveType.detail).lineSpacing(Gap.s2).padding(.horizontal, Gap.s2)
    }

    private func actions() -> some View {
        VStack(spacing: 0) {
            Button { coordinator.compare(site, .aerial) } label: {
                GuideLine(icon: "rectangle.split.2x1", title: "Compare aerial photos")
            }
            Divider()
            Button { annotate() } label: {
                GuideLine(icon: "square.and.pencil", title: "Note on this image",
                          detail: frame()?.caption)
            }
            Divider()
            Button { coordinator.openIndex(site) } label: {
                GuideLine(icon: "books.vertical", title: "Sources and image credits")
            }
        }.buttonStyle(LotPress()).plate()
    }

    private func frame() -> LotPhoto? {
        inspector.layer.photo(in: site) ?? site.aerial?.first
    }

    private func annotate() { coordinator.annotate(site, frame: frame()?.file) }
}

private struct TraceBoard: View {
    let study: TraceStudy
    let inspector: TraceInspection
    let photo: LotPhoto?
    let measuring: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                base()
                PlanAdapter(study: study, inspector: inspector, aerial: photo != nil, measuring: measuring)
                // The selected layer also appears at full size in the menu outside the drawing.
                orientation(proxy.size.width).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: Datum.radius))
        .overlay {
            RoundedRectangle(cornerRadius: Datum.radius)
                .strokeBorder(Ink.blue.opacity(0.4), lineWidth: 1)
        }
    }

    @ViewBuilder private func base() -> some View {
        if let photo {
            LotImage(file: photo.file, pixels: 1200)
                .overlay(Ink.shade.opacity(0.22))
        } else {
            Ink.panel
            SurveyGrid(step: 14).foregroundStyle(Ink.blue.opacity(0.18))
            SurveyGrid(step: 70).foregroundStyle(Ink.blue.opacity(0.22))
        }
    }

    private func orientation(_ side: CGFloat) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text(photo?.yearLabel() ?? "SCHEMATIC").font(Datum.micro).tracking(LetterSpacing.drawing)
                    .padding(.horizontal, Gap.s8).padding(.vertical, Gap.s6)
                    .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: Corner.r7))
                Spacer()
                northArrow()
            }
            Spacer()
            scaleBar(side)
        }.padding(Datum.gutter).allowsHitTesting(false)
    }

    private func northArrow() -> some View {
        HStack(spacing: Gap.s4) {
            Image(systemName: "location.north.fill").font(ArchiveType.smallest)
            Text("N").font(Datum.micro)
        }.padding(.horizontal, Gap.s8).padding(.vertical, Gap.s6)
            .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: Corner.r7))
            .accessibilityElement(children: .ignore).accessibilityLabel("North is up")
    }

    private func scaleBar(_ side: CGFloat) -> some View {
        HStack(spacing: Gap.s6) {
            Path { p in
                p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 5),
                            CGPoint(x: study.tickWidth(side), y: 5),
                            CGPoint(x: study.tickWidth(side), y: 0)])
            }
            .stroke(Ink.text, lineWidth: 1.5)
            .frame(width: study.tickWidth(side), height: 6)
            Text("≈ \(study.tickMeters()) m").font(Datum.micro)
        }.padding(.horizontal, Gap.s9).padding(.vertical, Gap.s6)
            .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: Corner.r7))
    }

}

private struct PlanAdapter: UIViewControllerRepresentable {
    let study: TraceStudy
    let inspector: TraceInspection
    let aerial: Bool
    let measuring: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> TraceController { TraceController(study: study) }
    func updateUIViewController(_ controller: TraceController, context: Context) {
        context.coordinator.adapter = self
        controller.update(delegate: context.coordinator, focus: inspector.focus, aerial: aerial, measuring: measuring)
    }

    final class Coordinator: TraceDelegate {
        var adapter: PlanAdapter
        init(_ adapter: PlanAdapter) { self.adapter = adapter }
        func didSelect(zone: Int) { adapter.inspector.select(zone) }
    }
}
