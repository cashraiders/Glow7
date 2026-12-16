import SwiftUI

struct LotDossier: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    let site: LotSite

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                hero()
                headline().insets()
                actions().insets()
                overview().insets()
                if !site.photos.isEmpty { photographs() }
                if let layer = site.preferredComparison() { beforeAfter(layer).insets() }
                if LotPlans.supports(site) { layouts().insets() }
                milestones().insets()
                studyLinks().insets()
            }.padding(.bottom, 30)
        }.scrollIndicators(.hidden)
            .lotSurface().toolbar(.hidden, for: .navigationBar)
            .onAppear { book.visit(site.id) }
    }

    private func hero() -> some View {
        ZStack(alignment: .top) {
            cover()
            HStack(spacing: 10) {
                RoundKey(title: "Back", icon: "chevron.left", overlay: true, action: back)
                Spacer()
                LotBookmark(site: site, overlay: true)
                Menu { SiteActions(site: site) } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44)
                        .background(Ink.shade.opacity(0.65), in: Circle()).foregroundStyle(Ink.text)
                }.accessibilityLabel("Site options")
            }.insets().padding(.top, 12)
        }
    }

    @ViewBuilder private func cover() -> some View {
        if let shot = site.cover() {
            Button { navigator.view(site, .street, shot) } label: {
                LotImage(file: shot.file, pixels: 1280).frame(height: 284)
                    .overlay(Datum.veil)
                    .overlay(alignment: .bottomTrailing) { photoCount(shot).padding(16) }
                    .clipShape(.rect(bottomLeadingRadius: 28, bottomTrailingRadius: 28))
            }.buttonStyle(LotPress()).accessibilityLabel("Open \(shot.accessibleTitle())")
        } else {
            LotSilhouette().frame(height: 150)
        }
    }
    private func photoCount(_ shot: LotPhoto) -> some View {
        Label("\(shot.yearLabel())    /    \(site.imageCountLabel())", systemImage: "photo.on.rectangle")
            .font(Datum.label).foregroundStyle(Ink.text).padding(9).background(Ink.shade.opacity(0.65), in: Capsule())
    }

    private func headline() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(site.typeName(), systemImage: site.siteIcon()).eyebrow(tint: Ink.orange)
                Spacer()
                Text(site.status.description()).compactBadge(tint: site.status.tint())
            }
            Text(site.name).font(Datum.title).tracking(-0.9).fixedSize(horizontal: false, vertical: true)
            Label(site.place(), systemImage: "mappin").foregroundStyle(Ink.muted)
        }
    }

    private func actions() -> some View {
        HStack(spacing: 10) {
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
            Image(systemName: symbol).font(.headline).frame(width: 50, height: 52)
                .plate(Ink.raised, radius: 15)
        }.buttonStyle(LotPress()).accessibilityLabel(label)
    }

    private func overview() -> some View {
        VStack(alignment: .leading, spacing: 17) {
            Text(site.story).font(.body).lineSpacing(5).textSelection(.enabled)
            HStack(spacing: 7) {
                stat("Opened", site.opened)
                Divider()
                stat("Closed", site.closed)
                Divider()
                stat("Years", site.span())
            }.padding(.vertical, 16).plate()
            if site.hasCoordinates() {
                Label(site.coordinateText(), systemImage: "scope")
                    .font(Datum.label).foregroundStyle(Ink.muted).textSelection(.enabled)
            }
        }
    }
    private func stat(_ heading: String, _ number: Int) -> some View {
        VStack(spacing: 5) {
            Text(String(number)).font(.title2.bold().monospacedDigit())
            Text(heading).eyebrow()
        }.frame(maxWidth: .infinity)
    }

    private func photographs() -> some View {
        VStack(spacing: 14) {
            HStack {
                LotSection(title: "Photographs")
                Button("View all", action: openGallery).font(.subheadline.weight(.semibold))
            }.insets()
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(site.photos.sorted { $0.year < $1.year }) { photo in
                        FrameTile(site: site, photo: photo, layer: .street).frame(width: 195)
                    }
                }.insets()
            }.scrollIndicators(.hidden)
        }
    }
    private func beforeAfter(_ layer: LotLayer) -> some View {
        let shots = site.frames(layer).sorted { $0.year < $1.year }
        return VStack(alignment: .leading, spacing: 14) {
            LotSection(title: layer == .aerial ? "From above" : "Side by side")
            if let first = shots.first, let last = shots.last {
                Button { navigator.compare(site, layer) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        ComparisonPane(first: first, last: last, split: .constant(0.49), blend: false)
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
            HStack(spacing: 15) {
                ZStack {
                    SurveyGrid(step: 11).foregroundStyle(Ink.blue.opacity(0.35))
                    Image(systemName: "square.split.bottomrightquarter").font(.largeTitle).foregroundStyle(Ink.blue)
                }.frame(width: 68, height: 68).plate(Ink.raised, radius: 12)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Plans & footprint").font(.headline)
                    Text(site.drawing == nil ? "Study the site outline" : "Includes an original floor plan")
                        .foregroundStyle(Ink.muted).font(.subheadline)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Ink.muted)
            }.multilineTextAlignment(.leading).padding(14).plate()
        }.buttonStyle(LotPress())
    }
    private func milestones() -> some View {
        VStack(spacing: 8) {
            HStack {
                LotSection(title: "Site history")
                Button("Build timeline", action: build).font(.subheadline.bold())
            }.padding(.bottom, 9)
            ForEach(Array(site.events.enumerated()), id: \.offset) { index, event in
                historyRow(event, last: index == site.events.count - 1)
            }
        }
    }
    private func historyRow(_ item: LotEvent, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Text(String(item.year)).font(.headline.monospacedDigit()).foregroundStyle(Ink.orange)
            VStack(spacing: 7) {
                Circle().fill(Ink.orange).frame(width: 9, height: 9).padding(.top, 6)
                Rectangle().fill(last ? Ink.clear : Ink.rule).frame(width: 1)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(item.title).font(.headline)
                Text(item.detail).font(.subheadline).lineSpacing(3).foregroundStyle(Ink.muted)
                Button { navigator.build(site, event: item) } label: {
                    Label("Add to timeline", systemImage: "plus").font(.footnote.weight(.semibold)).padding(.vertical, 8)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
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
