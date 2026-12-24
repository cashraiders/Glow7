import SwiftUI
import MapKit

struct AtlasMapBrowser: View {
    @Environment(AtlasSession.self) private var session
    @Environment(\.externalAccess) private var access
    @State private var preferDiagram: Bool?
    @State private var imagery = false
    @State private var resetCount = 0
    let results: [AtlasReading]
    let selection: AtlasReading
    let origin: AtlasPin
    private var polar: Bool { results.contains { !$0.pin.supportsMapTiles() } }
    private var survey: Bool {
        polar || (preferDiagram ?? (access?.offline == true || results.contains { $0.pin.site.owned() }))
    }

    var body: some View {
        AtlasMap(pins: results.map(\.pin), focus: selection.id, closeUp: session.closeUp,
                 survey: survey, imagery: imagery, resetCount: resetCount, select: choose)
            .frame(height: 285)
            .overlay(alignment: .topLeading) { mapControls() }
            .clipShape(.rect(cornerRadius: Datum.radius))
        paging()
        AtlasRecord(reading: selection, origin: origin, showsLocator: false)
        Text(mapNote())
            .font(ArchiveType.detail).foregroundStyle(Ink.muted)
    }

    private func mapNote() -> String {
        if polar {
            return "The diagram includes polar locations beyond the map’s coverage. Distances are straight-line estimates."
        }
        return "Distances are straight-line estimates. The diagram works offline. Street maps and imagery request tiles from Apple Maps for the area in view."
    }

    private func mapControls() -> some View {
        HStack(spacing: Gap.s6) {
            RoundKey(title: "Fit all sites", icon: "arrow.up.left.and.arrow.down.right", overlay: true, action: fit)
            if !survey {
                RoundKey(title: "Zoom to selected site", icon: "scope", overlay: true, action: zoom)
            }
            Menu {
                Button("Apple Maps", systemImage: "map") { setMap(imagery: false) }.disabled(polar)
                Button("Apple Maps imagery", systemImage: "globe.americas") { setMap(imagery: true) }.disabled(polar)
                Button("Offline diagram", systemImage: "square.grid.3x3") { preferDiagram = true }
            } label: {
                Image(systemName: "square.2.layers.3d")
                    .frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                    .foregroundStyle(Ink.text).background(Ink.shade.opacity(0.75), in: Circle())
            }.accessibilityLabel("Map style")
        }.padding(Gap.s8)
    }

    private func paging() -> some View {
        let index = results.firstIndex(where: { $0.id == selection.id }) ?? 0
        return HStack {
            RoundKey(title: "Previous site", icon: "chevron.left") { step(-1, from: index) }
                .disabled(results.count <= 1)
            Spacer()
            Menu {
                ForEach(results) { item in
                    Button(item.pin.site.name) { choose(item.pin) }
                }
            } label: {
                Label("\(index + 1) of \(results.count)", systemImage: "list.bullet")
                    .font(ArchiveType.numericMeasurement).frame(minHeight: Datum.minimumTarget)
            }.accessibilityLabel("Choose site, \(index + 1) of \(results.count)")
            Spacer()
            RoundKey(title: "Next site", icon: "chevron.right") { step(1, from: index) }
                .disabled(results.count <= 1)
        }
    }

    private func step(_ delta: Int, from index: Int) {
        guard !results.isEmpty else { return }
        let next = (index + delta + results.count) % results.count
        choose(results[next].pin)
    }

    private func choose(_ pin: AtlasPin) {
        session.selectedID = pin.id
        if !survey { zoom() }
    }

    private func fit() {
        session.closeUp = false
        resetCount += 1
    }

    private func zoom() {
        session.closeUp = true
        resetCount += 1
    }

    private func setMap(imagery: Bool) {
        preferDiagram = false
        self.imagery = imagery
    }
}

/// Anchor each group on its first point. Moving a centroid when adding a pin
/// could cause two groups that were separate to overlap again.
struct AtlasMarkerGroup: Identifiable {
    let anchor: AtlasPin
    let position: CGPoint
    var members: [AtlasPin]
    var id: String { anchor.id }

    static func group(_ pins: [AtlasPin], diameter: CGFloat, project: (AtlasPin) -> CGPoint) -> [Self] {
        var groups = [Self]()
        for pin in pins {
            let point = project(pin)
            if let index = groups.firstIndex(where: { $0.overlaps(point, diameter: diameter) }) {
                groups[index].members.append(pin)
            } else {
                groups.append(Self(anchor: pin, position: point, members: [pin]))
            }
        }
        return groups
    }

    private func overlaps(_ point: CGPoint, diameter: CGFloat) -> Bool {
        abs(position.x - point.x) < diameter && abs(position.y - point.y) < diameter
    }

    func includes(_ focus: String?) -> Bool {
        members.contains { $0.id == focus }
    }
}

struct AtlasMap: View {
    let pins: [AtlasPin]
    let focus: String?
    var closeUp = false
    var survey = true
    var imagery = false
    var resetCount = 0
    var line = false
    var loop = false
    var select: ((AtlasPin) -> Void)?
    @State private var position = MapCameraPosition.automatic

    var body: some View {
        if let bounds = AtlasBounds(pins.map(\.point)) {
            if survey {
                diagram(bounds)
            } else {
                tiles()
                    .onChange(of: viewport(), initial: true) { _, _ in
                        position = .region(region(bounds))
                    }
            }
        }
    }

    private struct Viewport: Equatable {
        let points: [AtlasPoint]
        let centerID: String?
        let resetCount: Int
    }

    private func viewport() -> Viewport {
        Viewport(points: pins.map(\.point), centerID: closeUp ? focus : nil, resetCount: resetCount)
    }

    private func region(_ bounds: AtlasBounds) -> MKCoordinateRegion {
        if closeUp, let center = pins.first(where: { $0.id == focus }) {
            return MKCoordinateRegion(center: coordinate(center.point), latitudinalMeters: 3000, longitudinalMeters: 3000)
        }
        let span = MKCoordinateSpan(latitudeDelta: min(170, max(0.04, bounds.height * 1.8)),
                                    longitudeDelta: min(359, max(0.04, bounds.width * 1.45)))
        return MKCoordinateRegion(center: coordinate(bounds.center), span: span)
    }

    private func coordinate(_ point: AtlasPoint) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
    }

    private func tiles() -> some View {
        Map(position: $position, interactionModes: [.pan, .zoom]) {
            ForEach(pins) { pin in
                Annotation(pin.site.name, coordinate: coordinate(pin.point)) {
                    marker(pin)
                }.annotationTitles(.hidden)
            }
        }
        .mapStyle(imagery ? MapStyle.hybrid(elevation: .flat) : MapStyle.standard(elevation: .flat, emphasis: .muted))
        .mapControls { MapScaleView() }
    }

    private func diagram(_ bounds: AtlasBounds) -> some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: .topLeading) {
                Ink.panel
                SurveyGrid(step: 26).foregroundStyle(Ink.rule.opacity(0.45))
                if line && pins.count > 1 { path(bounds, size: size) }
                ForEach(groups(bounds, size: size)) { group in
                    groupMarker(group).position(group.position)
                        .zIndex(group.includes(focus) ? 1 : 0)
                }
                legend()
            }
        }
    }

    private func groups(_ bounds: AtlasBounds, size: CGSize) -> [AtlasMarkerGroup] {
        AtlasMarkerGroup.group(pins, diameter: Datum.minimumTarget) { location($0, bounds: bounds, size: size) }
    }

    @ViewBuilder private func groupMarker(_ group: AtlasMarkerGroup) -> some View {
        if group.members.count == 1 { marker(group.anchor) }
        else if let select {
            Menu {
                ForEach(group.members) { pin in
                    Button { select(pin) } label: {
                        if pin.id == focus { Label(markerTitle(pin), systemImage: "checkmark") }
                        else { Text(markerTitle(pin)) }
                    }
                }
            } label: {
                groupBadge(group).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.accessibilityLabel("Choose from \(group.members.count) nearby sites")
        } else {
            groupBadge(group).accessibilityLabel(group.members.map { markerTitle($0) }.joined(separator: ", "))
        }
    }

    private func markerTitle(_ pin: AtlasPin) -> String {
        guard line, let i = pins.firstIndex(where: { $0.id == pin.id }) else { return pin.site.name }
        return "\(i + 1) · \(pin.site.name)"
    }

    private func groupBadge(_ group: AtlasMarkerGroup) -> some View {
        let selected = group.includes(focus)
        return HStack(spacing: Gap.s3) {
            Image(systemName: "square.stack.3d.up.fill")
            Text(String(group.members.count))
        }.font(Datum.label).minimumScaleFactor(0.65).lineLimit(1)
            .frame(width: 42, height: 32)
            .foregroundStyle(selected ? Ink.night : Ink.text)
            .background(selected ? Ink.orange : Ink.raised, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Ink.sun : Ink.blue, lineWidth: 1.5))
    }

    private func legend() -> some View {
        VStack {
            HStack {
                Spacer()
                Label("N", systemImage: "arrow.up").font(Datum.label).foregroundStyle(Ink.mint)
            }
            Spacer()
            Text("Site diagram · approximate scale").font(ArchiveType.caption).foregroundStyle(Ink.muted)
        }.padding(Datum.gutter).allowsHitTesting(false)
    }

    private func location(_ pin: AtlasPin, bounds: AtlasBounds, size: CGSize) -> CGPoint {
        let scale = bounds.plotScale(width: max(0, size.width - 62), height: max(0, size.height - 135))
        let projected = bounds.projected(pin.point)
        return CGPoint(x: size.width / 2 + projected.east * scale, y: size.height / 2 + 10 + projected.south * scale)
    }

    private func path(_ bounds: AtlasBounds, size: CGSize) -> some View {
        Path { path in
            for pin in pins {
                let position = location(pin, bounds: bounds, size: size)
                if path.isEmpty { path.move(to: position) }
                else { path.addLine(to: position) }
            }
            if loop { path.closeSubpath() }
        }
        .stroke(Ink.orange, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [6, 4]))
        .accessibilityHidden(true)
    }

    @ViewBuilder private func marker(_ pin: AtlasPin) -> some View {
        if let select {
            Button { select(pin) } label: {
                badge(pin).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.buttonStyle(.plain)
                .accessibilityLabel(pin.site.name)
                .accessibilityAddTraits(focus == pin.id ? .isSelected : [])
        } else {
            badge(pin).accessibilityLabel(pin.site.name)
        }
    }

    private func badge(_ pin: AtlasPin) -> some View {
        let selected = focus == pin.id
        return Group {
            if line, let index = pins.firstIndex(where: { $0.id == pin.id }) {
                Text(String(index + 1)).font(Datum.label)
            } else {
                Image(systemName: pin.site.siteIcon()).font(ArchiveType.detailBold)
            }
        }
        .frame(width: 31, height: 31)
        .foregroundStyle(selected ? Ink.night : Ink.text)
        .background(selected ? Ink.orange : Ink.raised, in: Circle())
        .overlay(Circle().strokeBorder(selected ? Ink.sun : Ink.blue, lineWidth: 1.5))
        .shadow(color: Ink.shade.opacity(0.6), radius: 3)
    }
}
