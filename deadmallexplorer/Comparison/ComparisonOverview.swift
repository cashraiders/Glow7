import SwiftUI

struct ComparisonOverview: View {
    let scale: ComparisonScale
    @Binding var mark: Int?
    private var pair: PairAnalysis { scale.pair }
    private var value: Int { scale.clamped(mark ?? scale.initial()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s16) {
            controller()
            ForEach(scale.snapshots(value)) { snapshot in reading(snapshot) }
            findings()
            records()
        }
    }

    private func controller() -> some View {
        VStack(spacing: Gap.s14) {
            heading()
            lanes()
            if scale.stops.count > 1 { slider() }
            HStack {
                stopsMenu()
                Spacer()
                ShareLink(item: scale.snapshotReport(at: value), subject: Text(pair.name()))
                    .accessibilityLabel("Share this reading")
            }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }.padding(Gap.s16).plate()
    }

    private func heading() -> some View {
        HStack(spacing: Gap.s6) {
            step(forward: false)
            Text(scale.axis.caption(value)).font(ArchiveType.numericHeading).multilineTextAlignment(.center)
                .foregroundStyle(Ink.orange).frame(maxWidth: .infinity).contentTransition(.numericText())
            step(forward: true)
        }
    }

    private func step(forward: Bool) -> some View {
        let target = scale.change(from: value, forward: forward)
        return RoundKey(title: forward ? "Next record" : "Previous record", icon: forward ? "chevron.right" : "chevron.left") {
            mark = target
        }.disabled(target == nil).opacity(target == nil ? 0.35 : 1)
    }

    private func lanes() -> some View {
        HStack(spacing: Gap.s10) {
            VStack(spacing: Datum.gutter) {
                ForEach(ComparisonSide.allCases) { side in side.marker() }
            }
            GeometryReader { geo in
                let width = max(0, geo.size.width - 6)
                ZStack(alignment: .leading) {
                    SurveyGrid(step: 16).foregroundStyle(Ink.rule.opacity(0.55))
                    VStack(spacing: Datum.gutter) {
                        ForEach(ComparisonSide.allCases) { side in
                            lane(pair.site(on: side), width: width)
                        }
                    }
                    Rectangle().fill(Ink.text).frame(width: 2)
                        .offset(x: 2 + scale.offset(value) * width)
                }
            }.frame(height: 58)
        }.accessibilityHidden(true)
    }

    private func lane(_ site: LotSite, width: CGFloat) -> some View {
        let start = scale.fraction(site.opened, for: site) * width
        let end = scale.fraction(site.closed, for: site) * width
        let color = pair.side(of: site).color()
        return ZStack(alignment: .leading) {
            Capsule().fill(color.opacity(0.46)).frame(width: max(2, end - start), height: 8)
                .offset(x: start + 3)
            ForEach(Array(Set(site.events.map(\.year))).sorted(), id: \.self) { year in
                Circle().fill(color).frame(width: 6, height: 6)
                    .offset(x: scale.fraction(year, for: site) * width)
            }
        }.frame(width: width + 6, height: 23, alignment: .leading)
    }

    private func slider() -> some View {
        VStack(spacing: 0) {
            let limits = Double(scale.domain.lowerBound)...Double(scale.domain.upperBound)
            Slider(value: Binding(get: { Double(value) }, set: { mark = Int($0.rounded()) }), in: limits, step: 1)
                .accessibilityLabel("Comparison year").accessibilityValue(scale.axis.caption(value))
            HStack {
                Text(scale.axis.shortLabel(scale.domain.lowerBound))
                Spacer()
                Text(scale.axis.shortLabel(scale.domain.upperBound))
            }.font(Datum.label).foregroundStyle(Ink.muted)
            Text("Bars show original use. Dots mark recorded events.")
                .font(ArchiveType.caption).foregroundStyle(Ink.muted).padding(.top, Gap.s10)
        }
    }

    private func stopsMenu() -> some View {
        Menu {
            Button("Go to nearest record", systemImage: "scope") { mark = scale.nearest(to: value) }
            Button("Reset position", systemImage: "arrow.counterclockwise") { mark = nil }
            Divider()
            ForEach(scale.stops, id: \.self) { stop in
                Button(scale.label(at: stop)) { mark = stop }
            }
        } label: { Label("Jump to record", systemImage: "calendar") }
    }

    private func reading(_ snapshot: ComparisonSnapshot) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            HStack {
                pair.side(of: snapshot.site).marker()
                Text(snapshot.site.name).font(ArchiveType.headline)
            }
            Text("\(String(snapshot.year)) · \(snapshot.phase().rawValue)")
                .font(ArchiveType.numericHeading).foregroundStyle(snapshot.phase().color())
            Text(snapshot.elapsed()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            if let title = snapshot.evidence() {
                Divider()
                Label(title, systemImage: "calendar").font(ArchiveType.detailStrong)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s15).plate()
            .accessibilityElement(children: .combine)
    }

    private func findings() -> some View {
        VStack(alignment: .leading, spacing: Gap.s13) {
            Text("Original use").eyebrow()
            fact("calendar", pair.openingText())
            fact("square.on.square", pair.sharedUse())
            fact("flag.checkered", pair.closingText())
            fact("hourglass", pair.durationReading())
            Divider()
            ForEach([pair.a, pair.b]) { site in
                HStack {
                    pair.side(of: site).marker()
                    Text(pair.spanLabel(site)).font(ArchiveType.numericHeading)
                    Spacer()
                    Text(pair.overlapShare(for: site)).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
            }
        }.padding(Gap.s16).plate()
    }

    private func fact(_ icon: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: Datum.gutter) {
            Image(systemName: icon).foregroundStyle(Ink.orange).frame(width: 22)
            Text(detail).font(ArchiveType.secondary).lineSpacing(Gap.s3)
        }
    }

    private func records() -> some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            LotSection(title: "Site records")
            ForEach([pair.a, pair.b]) { site in
                ComparisonSiteDetails(pair: pair, site: site)
            }
        }
    }
}

private struct ComparisonSiteDetails: View {
    @Environment(LotCoordinator.self) private var navigator
    let pair: PairAnalysis
    let site: LotSite

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack {
                pair.side(of: site).marker()
                Text(site.name).font(ArchiveType.headline)
                Spacer()
                LotBookmark(site: site, overlay: false)
            }
            Label(site.place(), systemImage: "mappin").font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            Text("\(site.typeName()) · \(site.status.description())").font(ArchiveType.control)
                .foregroundStyle(site.status.tint())
            DisclosureGroup("History") {
                Text(site.story).font(ArchiveType.secondary).lineSpacing(Gap.s3).textSelection(.enabled).padding(.vertical, Gap.s8)
            }
            Button("Open site", systemImage: "arrow.up.right") { navigator.open(site) }
                .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }.padding(Gap.s15).plate()
    }
}

struct ComparisonTimeline: View {
    @Environment(LotCoordinator.self) private var navigator
    let pair: PairAnalysis
    let axis: ComparisonAxis
    let inspect: (Int) -> Void
    @State private var filters = ComparisonEvents()
    @State private var matching = false

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            StudyModes(options: [false, true], selection: $matching) { $0 ? "Near matches" : "Chronology" }
            if matching {
                ComparisonMatches(pair: pair, axis: axis, inspect: inspect)
            } else {
                chronology()
            }
        }
    }

    private func chronology() -> some View {
        let groups = filters.groups(pair, axis: axis)
        return LazyVStack(alignment: .leading, spacing: Gap.s15) {
            controls()
            resultHeading(groups)
            if groups.isEmpty { empty() }
            ForEach(groups) { group in
                groupHeading(group)
                ForEach(group.moments) { moment in event(moment) }
            }
        }
    }

    private func controls() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            LotSearch(query: $filters.search, hint: "Event, site or year")
            HStack {
                scopePicker()
                Spacer()
                RoundKey(title: filters.newestFirst ? "Oldest first" : "Newest first",
                         icon: filters.newestFirst ? "arrow.up" : "arrow.down") { filters.newestFirst.toggle() }
            }
            Toggle("Only dates with events at both sites", isOn: $filters.bothOnly).font(ArchiveType.secondary)
            if !filters.search.trimmed().isEmpty {
                Text("Matches include the other events at that position.").font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func scopePicker() -> some View {
        Menu {
            Picker("Event filter", selection: $filters.scope) {
                ForEach(ComparisonEventScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: { Label(filters.scope.rawValue, systemImage: "line.3.horizontal.decrease.circle") }
    }

    private func resultHeading(_ groups: [ComparisonMomentGroup]) -> some View {
        HStack {
            LotSection(title: "Events", count: groups.reduce(0) { $0 + $1.moments.count })
            if !groups.isEmpty {
                ShareLink(item: filters.report(pair, axis: axis, groups: groups), subject: Text(pair.name()))
                    .accessibilityLabel("Share filtered events")
            }
        }
    }

    @ViewBuilder private func empty() -> some View {
        LotHint(icon: "calendar", headline: "No events here",
                detail: "Try aligning by a different date or including more phases.")
        if filters.filtered() { Button("Clear filters") { filters.clear() }.buttonStyle(LotPrimaryStyle()) }
    }

    private func groupHeading(_ group: ComparisonMomentGroup) -> some View {
        Button { inspect(group.id) } label: {
            HStack {
                Text(axis.caption(group.id)).font(ArchiveType.numericHeading).multilineTextAlignment(.leading)
                Spacer()
                if group.coversBoth() { Text("Both").compactBadge(tint: Ink.mint) }
                Image(systemName: "scope")
            }.frame(minHeight: Datum.minimumTarget)
        }.accessibilityHint("Show both sites at this position")
    }

    private func event(_ moment: LensMoment) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack {
                pair.side(of: moment.site).marker()
                Text(moment.site.name).font(ArchiveType.control)
                Spacer(minLength: 0)
                Text(String(moment.event.year)).font(Datum.label).foregroundStyle(Ink.muted)
            }
            Text(moment.event.title).font(ArchiveType.headline)
            Text(moment.event.detail).font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineSpacing(Gap.s3)
            illustrations(moment)
            eventActions(moment)
        }.padding(Gap.s15).plate()
    }

    @ViewBuilder private func illustrations(_ moment: LensMoment) -> some View {
        let items = moment.illustrations()
        if !items.isEmpty {
            ScrollView(.horizontal) {
                LazyHStack {
                    ForEach(items) { photo in
                        FrameTile(site: moment.site, photo: photo, layer: moment.site.comparisonLayer(of: photo))
                            .frame(width: 156)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func eventActions(_ moment: LensMoment) -> some View {
        HStack {
            Button("Add to timeline", systemImage: "calendar.badge.plus") {
                navigator.build(moment.site, event: moment.event)
            }
            Spacer()
            ShareLink(item: moment.excerpt()).accessibilityLabel("Share event")
        }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
    }
}
