import SwiftUI

struct AtlasReportPanel: View {
    @Environment(AtlasSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let route: AtlasItinerary
    @State private var format = AtlasFileFormat.text
    @State private var export: AtlasDocument?
    @State private var exporting = false
    @State private var notice: String?
    @State private var includeOwn = false

    var body: some View {
        let output = selection()
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    if route.sharesPersonalData() { privacy() }
                    if output.stops.isEmpty {
                        noStops()
                    } else {
                        summary(output)
                        exportOptions(output)
                        if let notice { status(notice) }
                        if output.stops.count > 2 {
                            AtlasDistanceTable(table: AtlasDistances(stops: output.stops))
                        }
                        if !output.legs.isEmpty { legList(output) }
                        stopList(output)
                    }
                }.insets().padding(.vertical, Gap.s14)
            }.lotSurface().navigationTitle("Route report")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
                .fileExporter(isPresented: $exporting, document: export, contentType: format.type(),
                              defaultFilename: "Afterlot route", onCompletion: finished)
                .onChange(of: includeOwn) { notice = nil }
                .onChange(of: format) { notice = nil }
        }
    }

    private func selection() -> AtlasItinerary {
        if includeOwn { return route }
        return AtlasItinerary(stops: route.stops.filter { !$0.site.owned() }, roundTrip: route.roundTrip)
    }

    private func privacy() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Toggle("Include personal sites", isOn: $includeOwn).font(ArchiveType.headline)
            Text("The report recalculates distances for included sites. Map files contain exact coordinates.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s14).plate()
    }

    private func noStops() -> some View {
        LotHint(icon: "lock", headline: "All stops are private",
                detail: "Enable personal sites to include these stops in a shared report.")
    }

    private func summary(_ route: AtlasItinerary) -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text(route.title()).font(Datum.heading)
            Text(route.countLabel()).compactBadge(tint: Ink.mint)
            value("Straight-line total", route.total())
            if let longest = route.longest() {
                value("Average leg", route.mean())
                value("Longest leg", longest.measurement.meters)
                Text(longest.heading()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }.padding(Gap.s14).plate()
    }

    private func value(_ label: String, _ meters: Double) -> some View {
        LabeledContent {
            Text(session.units.label(meters)).font(ArchiveType.numericMeasurement).foregroundStyle(Ink.sun)
        } label: { Text(label).font(ArchiveType.secondary) }
    }

    private func exportOptions(_ route: AtlasItinerary) -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            Text("Export").eyebrow()
            formatOptions()
            Text(format.description()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Button("Save \(format.rawValue) file") { prepare(route) }.buttonStyle(LotPrimaryStyle())
            ShareLink(item: route.share(session.units)) {
                Label("Share text summary", systemImage: "square.and.arrow.up")
                    .font(ArchiveType.control).foregroundStyle(Ink.orange).frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    private func formatOptions() -> some View {
        Picker("File format", selection: $format) {
            ForEach(AtlasFileFormat.allCases) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
    }

    private func prepare(_ route: AtlasItinerary) {
        notice = nil
        do {
            export = AtlasDocument(data: try format.data(route, units: session.units))
            exporting = true
        } catch { notice = "Could not prepare the route file." }
    }

    private func finished(_ result: Result<URL, Error>) {
        export = nil
        do { notice = "Saved " + (try result.get()).lastPathComponent }
        catch { notice = "Could not save this file. Check the destination and try again." }
    }

    private func status(_ text: String) -> some View {
        Text(text).font(ArchiveType.detailStrong).foregroundStyle(Ink.sun).accessibilityAddTraits(.isStaticText)
    }

    private func legList(_ route: AtlasItinerary) -> some View {
        let maximum = route.longest()?.measurement.meters ?? 0
        return VStack(alignment: .leading, spacing: Gap.s14) {
            LotSection(title: "Legs", count: route.legs.count)
            ForEach(route.legs) { leg in legRow(leg, maximum: maximum) }
        }
    }

    private func legRow(_ leg: AtlasLeg, maximum: Double) -> some View {
        VStack(alignment: .leading, spacing: Gap.s7) {
            Text(leg.heading()).font(ArchiveType.control)
            ProgressView(value: leg.measurement.meters, total: max(maximum, 1)).tint(Ink.orange).accessibilityHidden(true)
            Text(leg.measurement.relativeText(session.units)).font(Datum.label).foregroundStyle(Ink.mint)
            Text(session.units.label(leg.cumulative) + " total").font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.accessibilityElement(children: .combine)
    }

    private func stopList(_ route: AtlasItinerary) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            LotSection(title: "Locations", count: route.stops.count)
            ForEach(route.stops) { pin in
                Text(pin.locationText(session.coordinates)).font(ArchiveType.detail).textSelection(.enabled)
            }
        }
    }
}
