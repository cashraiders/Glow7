import SwiftUI

struct AtlasFilterPanel: View {
    @Environment(AtlasSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let index: AtlasIndex
    let origin: AtlasPin
    let membership: AtlasMembership
    @State var draft: AtlasQuery

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    LotSearch(query: $draft.text, hint: "Find a site, city or year")
                    distance()
                    place()
                    classification()
                    dates()
                    orderPicker()
                }.insets().padding(.vertical, Gap.s14)
            }
            .lotSurface().navigationTitle("Filter atlas")
            .scrollDismissesKeyboard(.immediately)
            .toolbar { controls() }
            .safeAreaInset(edge: .bottom) { confirmation() }
        }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("Reset") { draft.clearRules() } }
    }

    private func confirmation() -> some View {
        let count = index.results(draft, from: origin, membership: membership).count
        return Button(count == 1 ? "Show 1 site" : "Show \(count) sites", action: apply)
            .buttonStyle(LotPrimaryStyle()).insets().padding(.vertical, Gap.s10).background(Ink.night)
    }

    private func apply() {
        session.query = draft
        session.closeUp = false
        dismiss()
    }

    private func distance() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("From " + origin.site.name).eyebrow()
            radiusPicker()
            Divider()
            directionPicker()
            Text("Each direction covers 45° around the compass point. The reference site has no bearing.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s14).plate()
    }

    private func radiusPicker() -> some View {
        Picker("Within", selection: $draft.radius) {
            Text("Any distance").tag(nil as Double?)
            ForEach(radiusSteps(), id: \.self) { radius in
                Text(session.units.label(radius)).tag(Optional(radius))
            }
        }
    }

    private func radiusSteps() -> [Double] {
        var radii = index.suggestedRadii(from: origin, units: session.units)
        if let radius = draft.radius, !radii.contains(radius) {
            radii.append(radius)
            radii.sort()
        }
        return radii
    }

    private func directionPicker() -> some View {
        Picker("Bearing", selection: $draft.direction) {
            Text("Any direction").tag(nil as AtlasDirection?)
            ForEach(AtlasDirection.allCases) { direction in
                Text(direction.spoken()).tag(Optional(direction))
            }
        }
    }

    private func place() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Place").eyebrow()
            regionPicker()
            Divider()
            cityPicker()
        }.padding(Gap.s14).plate()
    }

    private func regionPicker() -> some View {
        let selection = Binding<String?>(get: { draft.region }, set: { draft.selectRegion($0) })
        return Picker("Region", selection: selection) {
            Text("All regions").tag(nil as String?)
            ForEach(index.regions(), id: \.self) { region in
                Text(region).tag(Optional(region))
            }
        }
    }

    private func cityPicker() -> some View {
        Picker("City", selection: $draft.city) {
            Text("All cities").tag(nil as String?)
            ForEach(index.cities(in: draft.region), id: \.self) { city in
                Text(city).tag(Optional(city))
            }
        }
    }

    private func classification() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Site details").eyebrow()
            scopePicker()
            Divider()
            typePicker()
            Divider()
            statusPicker()
        }.padding(Gap.s14).plate()
    }

    private func scopePicker() -> some View {
        Picker("Show", selection: $draft.scope) {
            ForEach(AtlasScope.allCases) { scope in Label(scope.rawValue, systemImage: scope.symbol()).tag(scope) }
        }
    }

    private func typePicker() -> some View {
        Picker("Type", selection: $draft.kind) {
            Text("All types").tag(nil as LotKind?)
            ForEach(LotKind.allCases) { kind in Label(kind.label(), systemImage: kind.symbol()).tag(Optional(kind)) }
        }
    }

    private func statusPicker() -> some View {
        Picker("Status", selection: $draft.status) {
            Text("Any status").tag(nil as LotStatus?)
            ForEach(LotStatus.allCases) { status in Text(status.description()).tag(Optional(status)) }
        }
    }

    @ViewBuilder private func dates() -> some View {
        if let range = index.years() {
            VStack(alignment: .leading, spacing: Gap.s9) {
                Toggle("In original use at year end", isOn: yearEnabled(range))
                if let year = draft.activeYear {
                    Stepper(String(year), value: selectedYear(range), in: range).font(ArchiveType.numericHeading)
                    if range.lowerBound != range.upperBound {
                        yearSlider(range)
                    }
                }
            }.padding(Gap.s14).plate()
        }
    }

    private func yearEnabled(_ range: ClosedRange<Int>) -> Binding<Bool> {
        Binding(get: { draft.activeYear != nil }, set: { enabled in
            draft.activeYear = enabled ? min(range.upperBound, max(range.lowerBound, origin.site.opened)) : nil
        })
    }

    private func selectedYear(_ range: ClosedRange<Int>) -> Binding<Int> {
        Binding(get: { draft.activeYear ?? range.lowerBound }, set: { draft.activeYear = $0 })
    }

    private func yearSlider(_ range: ClosedRange<Int>) -> some View {
        let value = Binding<Double>(get: { Double(draft.activeYear ?? range.lowerBound) },
                                    set: { draft.activeYear = Int($0.rounded()) })
        return Slider(value: value, in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
            .accessibilityLabel("Year").accessibilityValue(String(draft.activeYear ?? range.lowerBound))
    }

    private func orderPicker() -> some View {
        Picker("Sort by", selection: $draft.order) {
            ForEach(AtlasSort.allCases) { order in Label(order.rawValue, systemImage: order.symbol()).tag(order) }
        }.padding(Gap.s14).plate()
    }
}

struct AtlasSitePicker: View {
    enum Mode { case origin, stops }

    @Environment(AtlasSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let index: AtlasIndex
    let mode: Mode
    @State private var text = ""
    @State private var staged = AtlasPlan()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Datum.gutter) {
                    LotSearch(query: $text, hint: "Find a site, city or year")
                    if mode == .stops { selectionSummary() }
                    choices(index.matching(text))
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().scrollDismissesKeyboard(.immediately)
                .navigationTitle(mode == .origin ? "Measure from" : "Choose stops")
                .toolbar { controls() }
                .onAppear { staged = session.planner.current }
        }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        if mode == .stops {
            ToolbarItem(placement: .confirmationAction) {
                Button("Apply") {
                    session.planner.edit { $0 = staged }
                    dismiss()
                }
            }
        }
    }

    private func selectionSummary() -> some View {
        Text("\(staged.ids.count) of \(AtlasPlan.maximum) stops. Sites are added in selection order.")
            .font(ArchiveType.detail).foregroundStyle(Ink.muted)
    }

    @ViewBuilder private func choices(_ values: [AtlasPin]) -> some View {
        if values.isEmpty {
            LotHint(icon: "magnifyingglass", headline: "No matches", detail: "Try a shorter search.")
        } else {
            ForEach(values) { pin in choice(pin) }
        }
    }

    private func choice(_ pin: AtlasPin) -> some View {
        let selected = mode == .origin ? index.origin(session.originID)?.id == pin.id : staged.contains(pin.id)
        let enabled = mode == .origin || staged.canToggle(pin.id)
        return Button { select(pin) } label: {
            GuideLine(icon: pin.site.siteIcon(), title: pin.site.name, detail: choiceDetail(pin),
                      symbol: selected ? "checkmark.circle.fill" : "circle", tint: selected ? Ink.orange : Ink.muted)
        }.buttonStyle(LotPress()).plate().accessibilityAddTraits(selected ? .isSelected : [])
            .disabled(!enabled).opacity(enabled ? 1 : 0.4)
    }

    private func choiceDetail(_ pin: AtlasPin) -> String {
        if mode == .stops, let number = staged.number(pin.id) {
            return "Stop \(number) · " + pin.cityLabel()
        }
        return pin.cityLabel()
    }

    private func select(_ pin: AtlasPin) {
        switch mode {
        case .origin:
            session.chooseOrigin(pin)
            dismiss()
        case .stops:
            staged.toggle(pin.id)
        }
    }
}
