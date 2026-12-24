import SwiftUI

struct AtlasDistancePanel: View {
    @Environment(AtlasSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let index: AtlasIndex
    @State var start: AtlasPin
    @State var end: AtlasPin

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    endpoints()
                    distance()
                    bearings()
                    midpoint()
                    coordinates()
                    actions()
                }.insets().padding(.vertical, Gap.s14)
            }.lotSurface().navigationTitle("Compare locations")
                .toolbar { controls() }
        }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
        ToolbarItem(placement: .primaryAction) { ShareLink(item: report()) }
    }

    private func endpoints() -> some View {
        VStack(spacing: 0) {
            selector("From", pin: $start, excluding: end)
            HStack {
                Divider().frame(height: 1)
                RoundKey(title: "Swap sites", icon: "arrow.up.arrow.down", action: swapSites)
                Divider().frame(height: 1)
            }
            selector("To", pin: $end, excluding: start)
        }.padding(Datum.gutter).plate()
    }

    private func selector(_ title: String, pin: Binding<AtlasPin>, excluding other: AtlasPin) -> some View {
        Menu {
            ForEach(index.pins.filter { $0.id != other.id }) { candidate in
                Button(candidate.site.name) { pin.wrappedValue = candidate }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(title).eyebrow()
                    Text(pin.wrappedValue.site.name).font(ArchiveType.headline).foregroundStyle(Ink.text)
                    Text(pin.wrappedValue.cityLabel()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").foregroundStyle(Ink.orange)
            }.multilineTextAlignment(.leading).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func swapSites() {
        let prior = start
        start = end
        end = prior
    }

    private func distance() -> some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Straight-line distance").eyebrow()
            Text(session.units.label(start.point.distance(to: end.point)))
                .font(ArchiveType.displayBold).monospacedDigit().foregroundStyle(Ink.orange)
            Picker("Distance units", selection: $session.units) {
                ForEach(AtlasUnits.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
        }
    }

    private func bearings() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Initial bearing").eyebrow()
            bearingRow("Outbound", degrees: start.point.bearing(to: end.point))
            Divider()
            bearingRow("Return", degrees: end.point.bearing(to: start.point))
            Text("Bearings are measured clockwise from true north. The return bearing is calculated at the second site.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s14).plate()
    }

    private func bearingRow(_ label: String, degrees: Double?) -> some View {
        HStack {
            AtlasArrow(bearing: degrees).foregroundStyle(Ink.mint).frame(width: 26)
            Text(label).font(ArchiveType.control)
            Spacer()
            Text(AtlasDirection.label(degrees)).font(ArchiveType.numericMeasurement).foregroundStyle(Ink.mint)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func midpoint() -> some View {
        if let midpoint = start.point.midpoint(to: end.point) {
            VStack(alignment: .leading, spacing: Gap.s9) {
                Text("Geographic midpoint").eyebrow()
                pointText(midpoint)
                if let pin = index.closest(to: midpoint, excluding: [start.id, end.id]) {
                    nearby(pin, from: midpoint)
                }
            }.padding(Gap.s14).plate()
        }
    }

    private func nearby(_ pin: AtlasPin, from midpoint: AtlasPoint) -> some View {
        let distance = session.units.label(midpoint.distance(to: pin.point))
        return VStack(alignment: .leading, spacing: Gap.s7) {
            Text("Closest other site · \(distance) from midpoint").font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Button { end = pin } label: {
                Label(pin.site.name, systemImage: pin.site.siteIcon())
                    .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            }.accessibilityHint("Set as second site")
        }
    }

    private func coordinates() -> some View {
        @Bindable var session = session
        return VStack(alignment: .leading, spacing: Datum.gutter) {
            Picker("Coordinates", selection: $session.coordinates) {
                ForEach(AtlasCoordinateStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            coordinateRow(start)
            Divider()
            coordinateRow(end)
        }.padding(Gap.s14).plate()
    }

    private func coordinateRow(_ pin: AtlasPin) -> some View {
        VStack(alignment: .leading, spacing: Gap.s5) {
            Text(pin.site.name).font(ArchiveType.control)
            pointText(pin.point)
        }
    }

    private func pointText(_ point: AtlasPoint) -> some View {
        Text(session.coordinates.format(point)).font(Datum.label).foregroundStyle(Ink.mint).textSelection(.enabled)
    }

    private func actions() -> some View {
        let ids = Set(session.planner.current.ids).union([start.id, end.id])
        return VStack(alignment: .leading, spacing: Datum.gutter) {
            Button("Include both in route", action: includePair).buttonStyle(LotPrimaryStyle())
                .disabled(ids.count > AtlasPlan.maximum)
            Text("Adds missing stops to the end of the current route. Sharing includes both sites’ coordinates.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Button("Use \(start.site.name) as reference", action: useReference)
                .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func includePair() {
        session.planner.edit { $0.append([start.id, end.id]) }
        session.section = .route
        dismiss()
    }

    private func useReference() {
        session.chooseOrigin(start)
        session.selectedID = end.id
        dismiss()
    }

    private func report() -> String {
        let outbound = AtlasReading(end, from: start)
        let inbound = AtlasReading(start, from: end)
        return ["Afterlot · Straight-line distance", start.locationText(session.coordinates),
                end.locationText(session.coordinates), "Outbound: " + outbound.relativeText(session.units),
                "Return: " + inbound.relativeText(session.units)].joined(separator: "\n\n")
    }
}
