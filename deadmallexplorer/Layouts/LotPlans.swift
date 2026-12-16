import SwiftUI

struct LotPlans: View {
    @Environment(LotCoordinator.self) private var coordinator
    @State private var inspector = TraceInspection()
    let site: LotSite

    static func supports(_ site: LotSite) -> Bool {
        site.drawing != nil || TraceStudy.forSite(site.id) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                heading()
                if let study = TraceStudy.forSite(site.id) {
                    if site.frames(.aerial).count > 1 { layerSwitch() }
                    TraceBoard(study: study, inspector: inspector, photo: inspector.layer.photo(in: site))
                    reading(study)
                }
                if let drawing = site.drawing { drawingButton(drawing) }
                if let early = site.aerial?.first {
                    provenance(early)
                    actions()
                }
            }.insets().padding(.vertical, 16)
        }
        .navigationTitle("Site plans")
        .lotSurface()
    }

    private func heading() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(site.place()).eyebrow(tint: Ink.orange)
            Text(site.name).font(Datum.heading).tracking(-0.4)
        }
    }

    private func layerSwitch() -> some View {
        HStack(spacing: 4) {
            ForEach(SurveyLayer.allCases, id: \.rawValue) { option in
                layerButton(option)
            }
        }
        .padding(4).plate(radius: 15)
    }

    private func layerButton(_ option: SurveyLayer) -> some View {
        let active = inspector.layer == option
        return Button {
            inspector.layer = option
        } label: {
            HStack(spacing: 5) {
                Image(systemName: option == .schematic ? "square.dashed" : "airplane")
                Text(option.name(site))
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(active ? Ink.night : Ink.text)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(active ? Ink.orange : Ink.clear, in: .rect(cornerRadius: 11))
            .contentShape(Rectangle())
        }.buttonStyle(LotPress())
            .accessibilityLabel(option == .schematic ? "Schematic" : "Aerial view, \(option.name(site))")
            .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func reading(_ study: TraceStudy) -> some View {
        let zone = inspector.active(in: study)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(inspector.position(study)).eyebrow(tint: Ink.orange)
                    Text(zone.name).font(.headline)
                }
                Spacer(minLength: 0)
                stepButtons(study)
            }
            Text(zone.reading).font(.subheadline).lineSpacing(3)
                .foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(16).plate()
    }

    private func stepButtons(_ study: TraceStudy) -> some View {
        HStack(spacing: 6) {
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
        VStack(alignment: .leading, spacing: 7) {
            Label("Reading the plan", systemImage: "square.2.layers.3d")
                .font(.subheadline.weight(.semibold))
            Text("Select a number to read its history. The outlines follow the \(early.yearLabel()) aerial image and stay fixed when you switch years. Boundaries and distances are approximate.")
            Text("Source · \(early.author)").foregroundStyle(Ink.muted)
        }.font(.footnote).lineSpacing(2).padding(.horizontal, 2)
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

    var body: some View {
        GeometryReader { proxy in
            let side = proxy.size.width
            ZStack {
                base()
                strokes()
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        inspector.read(location, side: side, in: study)
                    }
                orientation(side)
                markers(side)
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

    private func strokes() -> some View {
        let focus = inspector.focus
        return Canvas { context, size in
            let scale = study.scale(size.width)
            if photo == nil { landmarks(&context, scale: scale) }
            for index in study.zones.indices where index != focus {
                outline(study.zones[index].boundary.path(scale: scale), in: &context)
            }
            highlight(study.zones[focus].boundary.path(scale: scale), in: &context)
        }.accessibilityHidden(true)
    }

    private func landmarks(_ context: inout GraphicsContext, scale: CGFloat) {
        for mark in study.context {
            let path = mark.path(scale: scale)
            switch mark {
            case .line:
                context.stroke(path, with: .color(Ink.blue.opacity(0.35)), lineWidth: 1.15)
            case .oval, .area:
                context.fill(path, with: .color(Ink.blue.opacity(0.08)))
                context.stroke(path, with: .color(Ink.blue.opacity(0.55)),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
    }

    private func outline(_ path: Path, in context: inout GraphicsContext) {
        if photo == nil {
            context.fill(path, with: .color(Ink.blue.opacity(0.14)))
        } else {
            context.stroke(path, with: .color(Ink.shade.opacity(0.7)), lineWidth: 3)
        }
        context.stroke(path, with: .color(photo == nil ? Ink.blue : Ink.text.opacity(0.85)), lineWidth: 1.2)
    }

    private func highlight(_ path: Path, in context: inout GraphicsContext) {
        context.fill(path, with: .color(Ink.orange.opacity(photo == nil ? 0.26 : 0.17)))
        if photo == nil {
            var hatch = context
            hatch.clip(to: path)
            hatch.stroke(hatching(path.boundingRect), with: .color(Ink.orange.opacity(0.6)), lineWidth: 1)
        } else {
            context.stroke(path, with: .color(Ink.shade.opacity(0.65)), lineWidth: 4)
        }
        context.stroke(path, with: .color(Ink.orange), lineWidth: 2)
    }

    private func hatching(_ box: CGRect) -> Path {
        var lines = Path()
        for x in stride(from: box.minX - box.height, through: box.maxX, by: 6) {
            lines.move(to: CGPoint(x: x, y: box.maxY))
            lines.addLine(to: CGPoint(x: x + box.height, y: box.minY))
        }
        return lines
    }

    private func orientation(_ side: CGFloat) -> some View {
        VStack(alignment: .leading) {
            HStack {
                Text("SCHEMATIC").font(Datum.micro).tracking(0.8)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: 7))
                Spacer()
                northArrow()
            }
            Spacer()
            scaleBar(side)
        }.padding(12).allowsHitTesting(false)
    }

    private func northArrow() -> some View {
        HStack(spacing: 4) {
            Image(systemName: "location.north.fill").font(.caption2)
            Text("N").font(Datum.micro)
        }.padding(.horizontal, 8).padding(.vertical, 6)
            .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: 7))
            .accessibilityElement(children: .ignore).accessibilityLabel("North is up")
    }

    private func scaleBar(_ side: CGFloat) -> some View {
        HStack(spacing: 6) {
            Path { p in
                p.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 0, y: 5),
                            CGPoint(x: study.tickWidth(side), y: 5),
                            CGPoint(x: study.tickWidth(side), y: 0)])
            }
            .stroke(Ink.text, lineWidth: 1.5)
            .frame(width: study.tickWidth(side), height: 6)
            Text("≈ \(study.tickMeters()) m").font(Datum.micro)
        }.padding(.horizontal, 9).padding(.vertical, 6)
            .background(Ink.shade.opacity(0.76), in: .rect(cornerRadius: 7))
    }

    private func markers(_ side: CGFloat) -> some View {
        ForEach(study.zones.indices, id: \.self) { index in
            let zone = study.zones[index]
            Button {
                inspector.select(index)
            } label: {
                pin(index, selected: inspector.selected(index))
            }
            .buttonStyle(LotPress())
            .accessibilityLabel("Zone \(index + 1), \(zone.name)")
            .accessibilityValue(inspector.selected(index) ? zone.reading : "")
            .accessibilityAddTraits(inspector.selected(index) ? .isSelected : [])
            .position(zone.center(study.scale(side)))
        }
    }

    private func pin(_ index: Int, selected: Bool) -> some View {
        Text(inspector.ordinal(index))
            .font(.system(size: 12, weight: .bold, design: .monospaced))
            .foregroundStyle(selected ? Ink.night : Ink.text)
            .frame(width: 29, height: 29)
            .background(selected ? Ink.orange : Ink.night, in: Circle())
            .overlay(Circle().strokeBorder(selected ? Ink.sun : Ink.blue, lineWidth: 1.5))
            .shadow(color: Ink.shade.opacity(0.48), radius: 4, y: 2)
            .frame(width: 44, height: 44)
            .contentShape(Circle())
    }
}
