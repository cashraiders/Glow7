import SwiftUI

struct LotDossier: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(LotDeskStore.self) private var desk
    @Environment(LotArchive.self) private var archive
    @Environment(\.dismiss) private var dismiss
    let site: LotSite

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s22) {
                hero()
                headline().insets()
                actions().insets()
                if site.id == "packard" {
                    Button { navigator.go(.plant(nil)) } label: {
                        GuideLine(icon: "cube", title: "Inspect model", detail: "Before and after the bridge collapse")
                    }.plate().buttonStyle(LotPress()).insets()
                }
                overview().insets()

                if !site.photos.isEmpty { photographs() }
                if let layer = site.preferredComparison() { beforeAfter(layer).insets() }
                if LotPlans.supports(site) { layouts().insets() }
                milestones().insets()
                studyLinks().insets()
                deskNotes().insets()
            }.padding(.bottom, Gap.s30)
        }.scrollIndicators(.hidden)
            .lotSurface().toolbar(.hidden, for: .navigationBar)
            .onAppear { book.visit(site.id) }

    }

    private func hero() -> some View {
        ZStack(alignment: .top) {
            cover()
            HStack(spacing: Gap.s10) {
                RoundKey(title: "Back", icon: "chevron.left", overlay: true, action: back)
                Spacer()
                LotBookmark(site: site, overlay: true)
                Menu { SiteActions(site: site) } label: {
                    Image(systemName: "ellipsis").font(ArchiveType.headline).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                        .background(Ink.shade.opacity(0.65), in: Circle()).foregroundStyle(Ink.text)
                }.accessibilityLabel("Site options")
            }.insets().padding(.top, Datum.gutter)
        }
    }

    @ViewBuilder private func cover() -> some View {
        if let shot = site.cover() {
            Button { navigator.view(site, .street, shot) } label: {
                LotImage(file: shot.file, pixels: 1280).frame(height: 284)
                    .overlay(Datum.veil)
                    .overlay(alignment: .bottomTrailing) { photoCount(shot).padding(Gap.s16) }
                    .clipShape(.rect(bottomLeadingRadius: 28, bottomTrailingRadius: 28))
            }.buttonStyle(LotPress()).accessibilityLabel("Open \(shot.accessibleTitle())")
        } else {
            LotSilhouette().frame(height: 150)
        }
    }
    private func photoCount(_ shot: LotPhoto) -> some View {
        Label("\(shot.yearLabel())    /    \(site.imageCountLabel())", systemImage: "photo.on.rectangle")
            .font(Datum.label).foregroundStyle(Ink.text).padding(Gap.s9).background(Ink.shade.opacity(0.65), in: Capsule())
    }

    private func headline() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack {
                Label(site.typeName(), systemImage: site.siteIcon()).eyebrow(tint: Ink.orange)
                Spacer()
                Text(site.status.description()).compactBadge(tint: site.status.tint())
            }
            Text(site.name).font(Datum.title).tracking(LetterSpacing.title).fixedSize(horizontal: false, vertical: true)
            Label(site.place(), systemImage: "mappin").foregroundStyle(Ink.muted)
        }
    }

    private func actions() -> some View {
        HStack(spacing: Gap.s10) {
            if let layer = site.preferredComparison() {
                Button { navigator.compare(site, layer) } label: {
                    Label("Compare", systemImage: "rectangle.split.2x1").lineLimit(1).minimumScaleFactor(0.78)
                }.buttonStyle(LotPrimaryStyle())
            } else {
                Button("Edit site") { navigator.edit(site) }.buttonStyle(LotPrimaryStyle())
            }
            utility("Build timeline", "calendar.badge.plus", build)
            utility("Write note", "square.and.pencil", note)
            utility("Add to collection", "folder.badge.plus", file)
        }
    }

    private func utility(_ label: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(ArchiveType.headline).frame(width: Datum.rowHeight, height: Datum.buttonHeight)
                .plate(Ink.raised, radius: Datum.primaryRadius)
        }.buttonStyle(LotPress()).accessibilityLabel(label)
    }

    private func overview() -> some View {
        VStack(alignment: .leading, spacing: Gap.s17) {
            Text(site.story).font(ArchiveType.body).lineSpacing(Gap.s5).textSelection(.enabled)
            HStack(spacing: Gap.s7) {
                stat("Opened", site.opened)
                Divider()
                stat("Closed", site.closed)
                Divider()
                stat("Years", site.span())
            }.padding(.vertical, Gap.s16).plate()
            if site.hasCoordinates() {
                Label(site.coordinateText(), systemImage: "scope")
                    .font(Datum.label).foregroundStyle(Ink.muted).textSelection(.enabled)
            }
        }
    }
    private func stat(_ heading: String, _ number: Int) -> some View {
        VStack(spacing: Gap.s5) {
            Text(String(number)).font(ArchiveType.numericStat)
            Text(heading).eyebrow()
        }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private func deskNotes() -> some View {
        let notes = desk.dispatches(for: site.id)
        let related = desk.related[site.id]
        VStack(alignment: .leading, spacing: Datum.gutter) {
            if !site.owned() {
                HStack {
                    Button(desk.watching(site.id) ? "On desk watchlist" : "Save to desk watchlist") {
                        Task { await desk.toggleWatch(siteId: site.id, reason: "Saved from the dossier") }
                    }.font(ArchiveType.control)
                    Spacer()
                    Button("Save local report") {
                        Task { await desk.sendReport(siteId: site.id, status: site.status.rawValue, note: "Opened from the dossier") }
                    }.font(ArchiveType.control)
                }
            }
            if let brief = related?.brief {
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Text("Desk brief").eyebrow(tint: Ink.orange)
                    Text(brief.focus).font(ArchiveType.headline)
                    Text(brief.caution).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                    Text(brief.lookFor.joined(separator: " · ")).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }.padding(Gap.s14).plate()
            }
            if let survey = related?.survey {
                GuideLine(icon: "binoculars", title: survey.condition, detail: survey.access, symbol: "")
                    .plate()
            }
            if !notes.isEmpty {
                LotSection(title: "Desk dispatches", count: notes.count)
                ForEach(notes) { item in
                    VStack(alignment: .leading, spacing: Gap.s6) {
                        Text(item.title).font(ArchiveType.headline)
                        Text(item.body).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                    }.padding(Gap.s14).plate()
                }
            }
            if let peers = related?.peers, !peers.isEmpty {
                LotSection(title: "Related on the desk", count: peers.count)
                ForEach(peers) { peer in
                    Button { if let next = archive.site(peer.id) { navigator.open(next) } } label: {
                        GuideLine(icon: "building.columns", title: peer.name, detail: "\(peer.city), \(peer.state)")
                    }.buttonStyle(LotPress()).plate()
                }
            }
            if let nearby = desk.nearby[site.id], !nearby.isEmpty {
                LotSection(title: "Nearby on the desk", count: nearby.count)
                ForEach(nearby) { hit in
                    Button { if let next = archive.site(hit.id) { navigator.open(next) } } label: {
                        GuideLine(icon: "location", title: hit.name, detail: String(format: "%.1f km · %@", hit.km, hit.city))
                    }.buttonStyle(LotPress()).plate()
                }
            }
            if let layers = desk.layers[site.id] {
                Text("Desk layers · \(layers.street.count) street · \(layers.aerial.count) aerial · \(layers.satellite.count) satellite")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func photographs() -> some View {
        VStack(spacing: Gap.s14) {
            HStack {
                LotSection(title: "Photographs")
                Button("View all", action: openGallery).font(ArchiveType.control)
            }.insets()
            ScrollView(.horizontal) {
                LazyHStack(spacing: Datum.gutter) {
                    ForEach(site.photos.sorted { $0.year < $1.year }) { photo in
                        FrameTile(site: site, photo: photo, layer: .street).frame(width: 195)
                    }
                }.insets()
            }.scrollIndicators(.hidden)
        }
    }
    private func beforeAfter(_ layer: LotLayer) -> some View {
        let shots = site.frames(layer).sorted { $0.year < $1.year }
        return VStack(alignment: .leading, spacing: Gap.s14) {
            LotSection(title: layer == .aerial ? "From above" : "Side by side")
            if let first = shots.first, let last = shots.last {
                Button { navigator.compare(site, layer) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        ComparisonPane(first: first, last: last, split: .constant(0.49))
                            .frame(height: 195).allowsHitTesting(false)
                        GuideLine(icon: "rectangle.split.2x1", title: "\(layer == .aerial ? "Compare aerial views" : "Compare photographs")",
                                  detail: "Drag the divider to trace the changes.")
                    }.plate().clipShape(.rect(cornerRadius: Datum.radius))
                }.buttonStyle(LotPress())
            }
            if site.frames(.satellite).count >= 2 {
                Button(action: orbital) {
                    GuideLine(icon: "globe.americas", title: "Satellite comparison", detail: "Sentinel-2 · 10 m per pixel")
                }.plate().buttonStyle(LotPress())
            }
        }
    }
    private func layouts() -> some View {
        Button(action: plans) {
            HStack(spacing: Gap.s15) {
                ZStack {
                    SurveyGrid(step: 11).foregroundStyle(Ink.blue.opacity(0.35))
                    Image(systemName: "square.split.bottomrightquarter").font(ArchiveType.display).foregroundStyle(Ink.blue)
                }.frame(width: 68, height: 68).plate(Ink.raised, radius: Corner.r12)
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text("Plans & footprint").font(ArchiveType.headline)
                    Text(site.drawing == nil ? "Study the site outline" : "Includes an original floor plan")
                        .foregroundStyle(Ink.muted).font(ArchiveType.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Ink.muted)
            }.multilineTextAlignment(.leading).padding(Gap.s14).plate()
        }.buttonStyle(LotPress())
    }
    private func milestones() -> some View {
        VStack(spacing: Gap.s8) {
            HStack {
                LotSection(title: "Site history")
                Button("Build timeline", action: build).font(ArchiveType.emphasis)
            }.padding(.bottom, Gap.s9)
            ForEach(Array(site.events.enumerated()), id: \.offset) { index, event in
                historyRow(event, last: index == site.events.count - 1)
            }
        }
    }
    private func historyRow(_ item: LotEvent, last: Bool) -> some View {
        HStack(alignment: .top, spacing: Gap.s13) {
            Text(String(item.year)).font(ArchiveType.numericHeading).foregroundStyle(Ink.orange)
            VStack(spacing: Gap.s7) {
                Circle().fill(Ink.orange).frame(width: 9, height: 9).padding(.top, Gap.s6)
                Rectangle().fill(last ? Ink.clear : Ink.rule).frame(width: 1)
            }
            VStack(alignment: .leading, spacing: Gap.s7) {
                Text(item.title).font(ArchiveType.headline)
                Text(item.detail).font(ArchiveType.secondary).lineSpacing(Gap.s3).foregroundStyle(Ink.muted)
                Button { navigator.build(site, event: item) } label: {
                    Label("Add to timeline", systemImage: "plus").font(ArchiveType.detailStrong).padding(.vertical, Gap.s8)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, Datum.gutter)
        }.fixedSize(horizontal: false, vertical: true)
    }
    private func studyLinks() -> some View {
        VStack(spacing: 0) {
            Button(action: notes) {
                GuideLine(icon: "note.text", title: "Site notes", detail: "\(book.notes(for: site.id).count) saved on this device")
            }
            if !site.sources.isEmpty || !site.photos.isEmpty {
                Divider()
                Button(action: sources) { GuideLine(icon: "books.vertical", title: "Sources & credits") }
            }
            if site.owned() {
                Divider()
                Button(action: edit) { GuideLine(icon: "pencil", title: "Edit site") }
            }
        }.buttonStyle(LotPress()).plate()
    }

    private func back() { dismiss() }
    private func build() { navigator.build(site) }
    private func note() { navigator.annotate(site) }
    private func notes() { navigator.openNotes(site) }
    private func file() { navigator.file(site) }
    private func openGallery() { navigator.openGallery(site) }
    private func plans() { navigator.openPlans(site) }
    private func orbital() { navigator.compare(site, .satellite) }
    private func sources() { navigator.openIndex(site) }
    private func edit() { navigator.edit(site) }
}

extension LotStatus {
    func tint() -> Color {
        switch self {
        case .closed: Ink.orange
        case .repurposed: Ink.mint
        case .demolished: Ink.red
        case .partial: Ink.blue
        }
    }
}
