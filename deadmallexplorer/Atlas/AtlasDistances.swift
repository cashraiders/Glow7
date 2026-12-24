import SwiftUI

/// A route can have up to 64 stops. Compute a single row of the distance table
/// on demand so the reference site can change independently of the route order.
nonisolated struct AtlasDistances {
    let stops: [AtlasPin]

    func reference(_ id: String?) -> AtlasPin? {
        stops.first { $0.id == id } ?? stops.first
    }

    func neighbors(_ pin: AtlasPin) -> [AtlasReading] {
        stops.filter { $0.id != pin.id }.map { AtlasReading($0, from: pin) }.sorted { $0.nearer(than: $1) }
    }

    func rank(_ pin: AtlasPin) -> Int? {
        stops.firstIndex { $0.id == pin.id }.map { $0 + 1 }
    }

    func rowLabel(_ pin: AtlasPin) -> String {
        guard let number = rank(pin) else { return pin.site.name }
        return "\(number). \(pin.site.name)"
    }

    func share(_ pin: AtlasPin, units: AtlasUnits) -> String {
        let heading = "Straight-line distance from " + pin.site.name
        let rows = neighbors(pin).map { rowLabel($0.pin) + " · " + $0.relativeText(units) }
        return ([heading] + rows).joined(separator: "\n")
    }

    /// The stop with the smallest total distance to all the others is a useful
    /// reference for a dispersed set of sites. Ties follow the user's stop order.
    func mostCentral() -> AtlasPin? {
        var minimum = Double.infinity
        var center: AtlasPin?
        for pin in stops {
            let sum = stops.reduce(0.0) { $0 + pin.point.distance(to: $1.point) }
            if sum < minimum {
                minimum = sum
                center = pin
            }
        }
        return center
    }
}

struct AtlasDistanceTable: View {
    @Environment(AtlasSession.self) private var session
    let table: AtlasDistances
    @State private var referenceID: String?
    @State private var expanded = false

    var body: some View {
        if let source = table.reference(referenceID) {
            DisclosureGroup(isExpanded: $expanded) {
                if expanded {
                    content(source)
                }
            } label: {
                Label("Compare all stops", systemImage: "ruler")
                    .font(ArchiveType.headline).frame(minHeight: Datum.minimumTarget)
            }.padding(Gap.s14).plate()
        }
    }

    private func content(_ source: AtlasPin) -> some View {
        let neighbors = table.neighbors(source)
        return VStack(alignment: .leading, spacing: Datum.gutter) {
            explanation()
            selector(source)
            if let maximum = neighbors.last?.meters {
                ForEach(neighbors) { item in
                    row(item, maximum: maximum)
                }
            }
            share(source)
        }.padding(.top, Gap.s9)
    }

    private func explanation() -> some View {
        Text("Distances from one stop to each of the others, regardless of route order. Choose a stop below to measure from it.")
            .font(ArchiveType.detail).foregroundStyle(Ink.muted)
    }

    private func selector(_ source: AtlasPin) -> some View {
        Menu {
            Button("Most central stop", systemImage: "scope", action: selectCenter)
            Divider()
            ForEach(table.stops) { pin in
                Button(table.rowLabel(pin)) { referenceID = pin.id }
            }
        } label: {
            HStack {
                Text(table.rowLabel(source)).font(ArchiveType.control).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
            }.foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
        }.accessibilityLabel("Measure from " + source.site.name)
    }

    private func selectCenter() {
        referenceID = table.mostCentral()?.id
    }

    private func row(_ item: AtlasReading, maximum: Double) -> some View {
        Button { referenceID = item.id } label: {
            VStack(alignment: .leading, spacing: Gap.s5) {
                Text(table.rowLabel(item.pin)).font(ArchiveType.control)
                measure(item, maximum: maximum)
            }.frame(maxWidth: .infinity, minHeight: Datum.minimumTarget, alignment: .leading)
                .contentShape(Rectangle()).multilineTextAlignment(.leading)
        }.buttonStyle(LotPress())
            .accessibilityLabel(item.pin.site.name + ", " + item.spokenText(session.units))
            .accessibilityHint("Make this the reference stop")
    }

    private func measure(_ item: AtlasReading, maximum: Double) -> some View {
        VStack(alignment: .leading, spacing: Gap.s4) {
            ProgressView(value: item.meters, total: max(maximum, 1)).tint(Ink.blue)
            Text(item.relativeText(session.units)).font(Datum.label).foregroundStyle(Ink.blue)
        }
    }

    private func share(_ source: AtlasPin) -> some View {
        ShareLink(item: table.share(source, units: session.units)) {
            Label("Share distances", systemImage: "square.and.arrow.up")
                .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
        }
    }
}
