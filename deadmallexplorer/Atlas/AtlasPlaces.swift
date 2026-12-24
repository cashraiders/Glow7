import SwiftUI

struct AtlasRecord: View {
    @Environment(AtlasSession.self) private var session
    @Environment(LotCoordinator.self) private var navigator
    let reading: AtlasReading
    let origin: AtlasPin
    var showsLocator = true
    private var pin: AtlasPin { reading.pin }
    private var isOrigin: Bool { pin.id == origin.id }

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            HStack(alignment: .top, spacing: Gap.s9) {
                recordButton()
                routeButton()
            }
            if !showsLocator { coordinates() }
            HStack(spacing: Gap.s8) {
                measurement()
                Spacer()
                if showsLocator {
                    RoundKey(title: "Locate on map", icon: "map") { session.locate(pin) }
                }
                options()
            }
        }.padding(Datum.gutter).plate()
    }

    private func recordButton() -> some View {
        Button { navigator.open(pin.site) } label: {
            HStack(spacing: Gap.s10) {
                thumbnail()
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(pin.site.name).font(ArchiveType.headline)
                    Text(pin.cityLabel()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                    Text(pin.site.lifespan()).font(Datum.label).foregroundStyle(Ink.sun)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.multilineTextAlignment(.leading).buttonStyle(LotPress()).accessibilityHint("Open site history")
    }

    @ViewBuilder private func thumbnail() -> some View {
        if let frame = pin.site.cover() {
            LotImage(file: frame.file, pixels: 220).frame(width: 56, height: 66)
                .clipShape(.rect(cornerRadius: Corner.r9)).accessibilityHidden(true)
        } else {
            Image(systemName: pin.site.siteIcon()).font(ArchiveType.panelTitle)
                .frame(width: 56, height: 66).plate(Ink.raised, radius: Corner.r9)
        }
    }

    private func routeButton() -> some View {
        let added = session.planner.current.contains(pin.id)
        let enabled = session.planner.current.canToggle(pin.id)
        return RoundKey(title: (added ? "Remove from route, " : "Add to route, ") + pin.site.name,
                        icon: added ? "checkmark" : "plus", active: added) {
            session.planner.toggle(pin.id)
        }.disabled(!enabled).opacity(enabled ? 1 : 0.4).accessibilityAddTraits(added ? .isSelected : [])
    }

    private func coordinates() -> some View {
        Text(session.coordinates.format(pin.point)).font(Datum.label).foregroundStyle(Ink.muted)
            .textSelection(.enabled).accessibilityLabel("Coordinates: " + session.coordinates.format(pin.point))
    }

    @ViewBuilder private func measurement() -> some View {
        if isOrigin {
            Label("Reference site", systemImage: "scope").font(ArchiveType.detailStrong).foregroundStyle(Ink.mint)
        } else {
            Button { session.measure(pin) } label: {
                HStack(spacing: Gap.s6) {
                    AtlasArrow(bearing: reading.bearing)
                    Text(reading.relativeText(session.units)).font(ArchiveType.numericMeasurement)
                }.foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            }.accessibilityLabel(reading.spokenText(session.units) + " from " + origin.site.name)
                .accessibilityHint("Compare locations")
        }
    }

    private func options() -> some View {
        Menu {
            if !isOrigin {
                Button("Measure from here", systemImage: "scope") { session.chooseOrigin(pin) }
                Button("Compare locations", systemImage: "ruler") { session.measure(pin) }
            }
            Button("Open site", systemImage: "doc.text") { navigator.open(pin.site) }
            Button("Add to collection", systemImage: "folder.badge.plus") { navigator.file(pin.site) }
            Button("Write note", systemImage: "square.and.pencil") { navigator.annotate(pin.site) }
            ShareLink(item: pin.locationText(session.coordinates)) {
                Label("Share coordinates", systemImage: "square.and.arrow.up")
            }
        } label: {
            Image(systemName: "ellipsis").frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                .background(Ink.raised, in: Circle())
        }.accessibilityLabel("Options for \(pin.site.name)")
    }
}

struct AtlasArrow: View {
    let bearing: Double?

    var body: some View {
        Image(systemName: bearing == nil ? "circle" : "arrow.up")
            .rotationEffect(.degrees(bearing ?? 0)).accessibilityHidden(true)
    }
}

struct AtlasPlaces: View {
    @Environment(AtlasSession.self) private var session
    let matches: [AtlasReading]
    let origin: AtlasPin

    var body: some View {
        let groups = session.grouping.groups(matches)
        groupPicker()
        overview(groups)
        ForEach(groups) { group in
            AtlasGroupCard(group: group, total: matches.count, origin: origin)
        }
    }

    private func groupPicker() -> some View {
        @Bindable var session = session
        return Picker("Group by", selection: $session.grouping) {
            ForEach(AtlasGrouping.allCases) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
    }

    private func overview(_ groups: [AtlasGroup]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            LotSection(title: session.grouping.rawValue, count: groups.count)
            Text("Share of the \(matches.count) matching sites. Expand a place to see its records.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }
}

private struct AtlasGroupCard: View {
    @Environment(AtlasSession.self) private var session
    let group: AtlasGroup
    let total: Int
    let origin: AtlasPin

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Datum.gutter) {
                distribution()
                actions()
                ForEach(group.readings) { AtlasRecord(reading: $0, origin: origin) }
            }.padding(.top, Gap.s10)
        } label: {
            VStack(alignment: .leading, spacing: Gap.s9) {
                title()
                shareBar()
                locations()
            }
        }.padding(Gap.s14).plate(Ink.raised.opacity(0.5))
    }

    private func title() -> some View {
        HStack {
            Text(group.name).font(ArchiveType.headline).foregroundStyle(Ink.text)
            Spacer()
            Text(String(group.readings.count)).compactBadge(tint: Ink.mint)
        }
    }

    private func shareBar() -> some View {
        HStack {
            ProgressView(value: Double(group.readings.count), total: Double(total)).tint(Ink.mint)
            Text(group.percentage(of: total)).font(Datum.label)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Share of matches")
            .accessibilityValue(group.percentage(of: total))
    }

    private func locations() -> some View {
        Text([group.historicalRange(), group.distanceRange(session.units)].compactMap { $0 }.joined(separator: " · "))
            .font(ArchiveType.detail).foregroundStyle(Ink.muted)
    }

    private func distribution() -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135))], alignment: .leading, spacing: Gap.s8) {
            ForEach(group.breakdown(), id: \.kind) { entry in
                Label("\(entry.kind.rawValue) · \(entry.count)", systemImage: entry.kind.symbol())
                    .font(ArchiveType.detailStrong).foregroundStyle(Ink.sun)
            }
        }
    }

    private func actions() -> some View {
        let ids = group.readings.map(\.id)
        let extra = Set(ids).subtracting(session.planner.current.ids).count
        return VStack(alignment: .leading, spacing: Gap.s4) {
            Button("Show only this place") { session.showGroup(group) }
            Button("Add \(extra) to route") {
                session.planner.edit { $0.append(ids) }
                session.section = .route
            }.disabled(extra == 0 || session.planner.current.ids.count + extra > AtlasPlan.maximum)
        }.buttonStyle(.bordered).font(ArchiveType.control)
    }
}
