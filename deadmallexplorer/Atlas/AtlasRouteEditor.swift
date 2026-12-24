import SwiftUI

struct AtlasRouteEditor: View {
    @Environment(AtlasSession.self) private var session
    @State private var clearPrompt = false
    @State private var noShortcut = false
    @State private var focus: String?
    let index: AtlasIndex
    let matches: [AtlasReading]
    private var planner: AtlasPlanner { session.planner }

    var body: some View {
        let itinerary = planner.current.itinerary(in: index)
        heading(itinerary)
        if itinerary.stops.isEmpty {
            empty()
        } else {
            diagram(itinerary)
            if !itinerary.legs.isEmpty { overview(itinerary) }
            stopActions(itinerary)
            stopList(itinerary)
            if let last = itinerary.legs.last, itinerary.roundTrip {
                returnLeg(last)
            }
            saveActions(itinerary)
        }
        help()
    }

    private func heading(_ route: AtlasItinerary) -> some View {
        HStack {
            LotSection(title: "Stops", count: route.stops.count)
            historyButton("Undo", icon: "arrow.uturn.backward", enabled: planner.canUndo, action: planner.undo)
            historyButton("Redo", icon: "arrow.uturn.forward", enabled: planner.canRedo, action: planner.redo)
            routeMenu(route)
        }
    }

    private func historyButton(_ label: String, icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        RoundKey(title: label, icon: icon, action: action).disabled(!enabled).opacity(enabled ? 1 : 0.4)
    }

    private func routeMenu(_ route: AtlasItinerary) -> some View {
        Menu {
            addOptions()
            if !route.stops.isEmpty {
                Button("Save as collection", systemImage: "folder.badge.plus") { session.sheet = .save }
                Button("Route report", systemImage: "doc.text") { session.sheet = .report }
                Button("Clear route", systemImage: "trash", role: .destructive) { clearPrompt = true }
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                .background(Ink.raised, in: Circle())
        }
        .accessibilityLabel("Route options")
        .confirmationDialog("Clear route?", isPresented: $clearPrompt, titleVisibility: .visible) {
            Button("Clear stops", role: .destructive, action: planner.clear)
        } message: { Text("Saved collections stay in your library.") }
    }

    @ViewBuilder private func addOptions() -> some View {
        Button("Choose stops", systemImage: "plus.circle") { session.sheet = .addStops }
        Button("Import stops", systemImage: "folder") { session.sheet = .importStops }
        if let nearest = nextStop() {
            Button("Add nearest · \(nearest.site.name)", systemImage: "location") { planner.toggle(nearest.id) }
        }
    }

    private func nextStop() -> AtlasPin? {
        let ids = planner.current.ids
        guard ids.count < AtlasPlan.maximum, let last = index.pin(ids.last) else { return nil }
        return index.closest(to: last.point, excluding: Set(ids))
    }

    private func empty() -> some View {
        VStack(spacing: Gap.s14) {
            LotHint(icon: "point.topleft.down.to.point.bottomright.curvepath", headline: "Connect sites",
                    detail: "Pick locations in order or start with bookmarks, a collection or the sites in your current results.")
            Button("Choose stops") { session.sheet = .addStops }.buttonStyle(LotPrimaryStyle())
            Button("Import stops") { session.sheet = .importStops }
                .font(ArchiveType.headline).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            if !matches.isEmpty && matches.count <= AtlasPlan.maximum {
                Button("Use all results (\(matches.count))") {
                    planner.edit { $0.append(matches.map(\.id)) }
                }.buttonStyle(.bordered)
            }
        }
    }

    private func diagram(_ route: AtlasItinerary) -> some View {
        let selected = activePin(route)
        return VStack(alignment: .leading, spacing: Gap.s8) {
            AtlasMap(pins: route.stops, focus: selected?.id, line: true, loop: route.roundTrip) { focus = $0.id }
                .frame(height: 220).clipShape(.rect(cornerRadius: Datum.radius))
            if let selected, let number = planner.current.number(selected.id) {
                Text("Stop \(number) · \(selected.site.name)").font(ArchiveType.control).foregroundStyle(Ink.sun)
            }
        }
    }

    private func activePin(_ route: AtlasItinerary) -> AtlasPin? {
        route.stops.first { $0.id == focus } ?? route.stops.first
    }

    private func overview(_ route: AtlasItinerary) -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text("Straight-line total").eyebrow()
            Text(session.units.label(route.total())).font(ArchiveType.displayBold).foregroundStyle(Ink.orange)
            Text(summary(route)).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Divider()
            Toggle("Return to first stop", isOn: loopBinding()).font(ArchiveType.control)
        }.padding(Gap.s14).plate()
    }

    private func summary(_ route: AtlasItinerary) -> String {
        let cities = route.cities().count
        let cityCount = cities == 1 ? "1 city" : "\(cities) cities"
        let legCount = route.legs.count == 1 ? "1 leg" : "\(route.legs.count) legs"
        return [cityCount, legCount, session.units.label(route.mean()) + " per leg"].joined(separator: " · ")
    }

    private func loopBinding() -> Binding<Bool> {
        Binding(get: { planner.current.roundTrip }, set: { enabled in
            planner.edit { $0.roundTrip = enabled }
        })
    }

    private func stopActions(_ route: AtlasItinerary) -> some View {
        HStack {
            Menu { addOptions() } label: {
                Label("Stops", systemImage: "plus.circle").frame(minHeight: Datum.minimumTarget)
            }
            Spacer()
            if route.stops.count > 1 { reorderMenu() }
        }.font(ArchiveType.control).foregroundStyle(Ink.orange)
    }

    private func reorderMenu() -> some View {
        Menu {
            ForEach(AtlasRouteOrder.allCases) { order in
                Button(order.rawValue, systemImage: order.symbol()) {
                    noShortcut = !planner.arrange(order, in: index)
                }
            }
        } label: {
            Label("Reorder", systemImage: "arrow.up.arrow.down").frame(minHeight: Datum.minimumTarget)
        }.alert("No shorter route found", isPresented: $noShortcut) {
            Button("OK", role: .cancel) {}
        } message: { Text("Choosing the nearest remaining site at each step did not improve the total.") }
    }

    private func stopList(_ route: AtlasItinerary) -> some View {
        ForEach(Array(route.stops.enumerated()), id: \.element.id) { position, pin in
            let leg = position > 0 ? route.legs[position - 1] : nil
            AtlasStopRow(pin: pin, position: position, count: route.stops.count, incoming: leg,
                         selected: activePin(route)?.id == pin.id) { focus = pin.id }
        }
    }

    private func returnLeg(_ leg: AtlasLeg) -> some View {
        Label("Return to \(leg.end.site.name) · \(leg.measurement.relativeText(session.units))",
              systemImage: "arrow.uturn.backward")
            .font(ArchiveType.detailStrong).foregroundStyle(Ink.mint)
    }

    private func saveActions(_ route: AtlasItinerary) -> some View {
        VStack(spacing: Datum.gutter) {
            Button("Save as collection") { session.sheet = .save }.buttonStyle(LotPrimaryStyle())
            Button { session.sheet = .report } label: {
                Label("Report & export · \(route.countLabel())", systemImage: "square.and.arrow.up")
                    .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    private func help() -> some View {
        Text("Routes stay here until you leave the atlas. Save a collection to keep stop order. Straight lines are for comparison and do not indicate road distance or site access.")
            .font(ArchiveType.detail).foregroundStyle(Ink.muted).lineSpacing(Gap.s3)
    }
}

private struct AtlasStopRow: View {
    @Environment(AtlasSession.self) private var session
    @Environment(LotCoordinator.self) private var navigator
    let pin: AtlasPin
    let position: Int
    let count: Int
    let incoming: AtlasLeg?
    let selected: Bool
    let focus: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack(spacing: Gap.s8) {
                stopButton()
                options()
            }
            if let incoming { distance(incoming) }
        }.padding(Datum.gutter).plate(selected ? Ink.raised : Ink.panel)
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Move earlier") { move(position - 1) }
            .accessibilityAction(named: "Move later") { move(position + 1) }
    }

    private func stopButton() -> some View {
        Button(action: focus) {
            HStack(spacing: Datum.gutter) {
                Text(String(position + 1)).compactBadge(tint: selected ? Ink.sun : Ink.blue)
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(pin.site.name).font(ArchiveType.headline)
                    Text(pin.cityLabel()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.multilineTextAlignment(.leading).buttonStyle(LotPress())
            .accessibilityHint("Highlight on the diagram").accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func distance(_ leg: AtlasLeg) -> some View {
        HStack(spacing: Gap.s8) {
            AtlasArrow(bearing: leg.measurement.bearing).foregroundStyle(Ink.mint)
            Text(leg.measurement.relativeText(session.units)).font(Datum.label)
            Spacer()
            Text(session.units.label(leg.cumulative) + " total").font(ArchiveType.caption).foregroundStyle(Ink.muted)
        }.accessibilityElement(children: .combine)
    }

    private func options() -> some View {
        Menu {
            Button("Open site", systemImage: "doc.text") { navigator.open(pin.site) }
            if position > 0 { moveButton("Move earlier", icon: "arrow.up", to: position - 1) }
            if position + 1 < count { moveButton("Move later", icon: "arrow.down", to: position + 1) }
            if position > 1 { moveButton("Make first", icon: "arrow.up.to.line", to: 0) }
            if position + 2 < count { moveButton("Make last", icon: "arrow.down.to.line", to: count - 1) }
            Button("Remove stop", systemImage: "minus.circle", role: .destructive) { session.planner.toggle(pin.id) }
        } label: {
            Image(systemName: "ellipsis.circle").font(ArchiveType.section)
                .frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
        }.accessibilityLabel("Edit stop \(position + 1), \(pin.site.name)")
    }

    private func moveButton(_ label: String, icon: String, to position: Int) -> some View {
        Button(label, systemImage: icon) { move(position) }
    }

    private func move(_ target: Int) {
        session.planner.move(pin.id, to: target)
        focus()
    }
}
