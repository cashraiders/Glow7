import SwiftUI

struct LotExplore: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(LotCoordinator.self) private var coordinator
    @State private var model = ExploreModel()
    @AppStorage("lot.grid") private var grid = false

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s19) {
                masthead().insets()
                if model.searching {
                    LotSearch(query: $model.filter.search, hint: "Site, city, year or story", focus: true).insets()
                }
                if model.showsFeatures(), let site = archive.site("packard") {
                    PlantFeature(site: site)
                }
                archiveContents(model.results(archive, book))
                if model.showsFeatures() {
                    DeskBriefingCard().insets()
                    DeskFeaturedStrip()
                }
            }.padding(.top, Datum.gutter).padding(.bottom, Gap.s28)
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
            .lotSurface().toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $model.filtering) { ArchiveRefiner(draft: model.filter, apply: model.apply) }
    }

    private func masthead() -> some View {
        HStack(spacing: Gap.s10) {
            AfterlotMark().frame(width: 43)
            Text("Afterlot").font(Datum.title).tracking(LetterSpacing.masthead).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            RoundKey(title: model.searching ? "Close search" : "Search archive",
                     icon: model.searching ? "xmark" : "magnifyingglass", active: model.searching, action: model.toggleSearch)
            RoundKey(title: "Add site", icon: "plus", active: true) { coordinator.edit() }
        }
    }

    private func archiveContents(_ sites: [LotSite]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            heading(sites.count).insets()
            categories()
            if sites.isEmpty { noResults() }
            else { SiteShelf(sites: sites, grid: grid).insets() }
        }
    }

    private func heading(_ count: Int) -> some View {
        HStack(spacing: Gap.s8) {
            LotSection(title: model.searching ? "Results" : "Site archive", count: count)
            Button { coordinator.show(.lens) } label: {
                Image(systemName: "clock.arrow.circlepath").font(ArchiveType.headline).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.accessibilityLabel("Explore by year")
            Button(action: changeMode) {
                Image(systemName: grid ? "list.bullet" : "square.grid.2x2")
                    .font(ArchiveType.layoutIcon).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.accessibilityLabel(grid ? "List view" : "Grid view")
            Button(action: model.showFilters) {
                Image(systemName: "slider.horizontal.3")
                    .font(ArchiveType.filterIcon).frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
                    .foregroundStyle(model.filter.hasRules() || model.filter.changesOrder() ? Ink.orange : Ink.text)
            }.accessibilityLabel("Filter and sort")
        }.buttonStyle(LotPress())
    }

    private func changeMode() { grid.toggle() }

    private func categories() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.s8) {
                category(nil)
                ForEach(LotKind.allCases) { type in category(type) }
            }.insets()
        }.scrollIndicators(.hidden)
    }

    private func category(_ kind: LotKind?) -> some View {
        Button { model.choose(kind) } label: {
            LotChip(title: kind?.label() ?? "All", icon: kind?.symbol(), selected: model.isSelected(kind))
        }.buttonStyle(LotPress())
    }

    private func noResults() -> some View {
        VStack {
            LotHint(icon: "rectangle.and.text.magnifyingglass", headline: "No sites match",
                    detail: "Try a different city, year or site type.")
            Button("Clear filters", action: model.clear)
                .buttonStyle(.bordered)
            Button("Add a site") { coordinator.edit() }.padding(Gap.s8)
        }.insets()
    }
}

struct SiteShelf: View {
    let sites: [LotSite]
    var grid = false
    var body: some View {
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: Datum.gutter)], spacing: Gap.s14) {
                ForEach(sites) { item in SiteTile(site: item, grid: true) }
            }
        } else {
            LazyVStack(spacing: Gap.s13) {
                ForEach(sites) { item in SiteTile(site: item, grid: false) }
            }
        }
    }
}

struct SiteTile: View {
    @Environment(LotCoordinator.self) private var coordinator
    let site: LotSite
    let grid: Bool
    var body: some View {
        Button(action: open) {
            if grid { poster() } else { row() }
        }.plate().buttonStyle(LotPress())
            .accessibilityLabel(site.name).accessibilityValue(site.place() + ", " + site.lifespan())
            .overlay(alignment: .topTrailing) { LotBookmark(site: site, overlay: grid).padding(grid ? Gap.s7 : Gap.s2) }
            .contextMenu { SiteActions(site: site) }
    }
    private func row() -> some View {
        HStack(spacing: Gap.s14) {
            image().frame(width: 104, height: 108).clipShape(.rect(cornerRadius: Corner.r13))
            labels()
            Spacer(minLength: 0)
        }.padding(Gap.s9).contentShape(Rectangle())
    }
    private func poster() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            image().frame(height: 134)
            labels().padding(Datum.gutter)
        }.clipShape(.rect(cornerRadius: Datum.radius))
    }
    private func image() -> some View {
        LotImage(file: site.cover()?.file ?? "", pixels: grid ? 640 : 420)
    }
    private func labels() -> some View {
        VStack(alignment: .leading, spacing: Gap.s7) {
            HStack(spacing: Gap.s6) {
                Image(systemName: site.siteIcon())
                Text(site.typeName()).textCase(.uppercase).tracking(LetterSpacing.kind)
            }.font(Datum.micro).foregroundStyle(Ink.orange)
            Text(site.name).font(ArchiveType.headline).tracking(LetterSpacing.site).foregroundStyle(Ink.text)
                .lineLimit(2, reservesSpace: grid).padding(.trailing, grid ? 0 : Gap.s13)
            Text(site.place()).font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineLimit(1)
            Text(site.lifespan()).font(Datum.label).foregroundStyle(Ink.muted)
        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func open() { coordinator.open(site) }
}

struct SiteActions: View {
    @Environment(LotCoordinator.self) private var coordinator
    let site: LotSite
    var body: some View {
        Button("Add to collection", systemImage: "folder.badge.plus", action: file)
        Button("Write note", systemImage: "square.and.pencil", action: note)
        Button("Build timeline", systemImage: "calendar.badge.plus", action: timeline)
        if let layer = site.preferredComparison() {
            Button("Compare images", systemImage: "rectangle.split.2x1") { coordinator.compare(site, layer) }
        }
        Button("Compare sites", systemImage: "rectangle.split.2x1.fill") {
            coordinator.go(.research(.comparison(site.id)))
        }
        if site.hasCoordinates() {
            Button("Locate in atlas", systemImage: "map") { coordinator.go(.research(.atlas(site.id))) }
        }
        if site.owned() { Button("Edit site", systemImage: "pencil", action: edit) }
        ShareLink(item: site.outline()) { Label("Share site history", systemImage: "square.and.arrow.up") }
    }
    private func file() { coordinator.file(site) }
    private func note() { coordinator.annotate(site) }
    private func timeline() { coordinator.build(site) }
    private func edit() { coordinator.edit(site) }
}

extension LotSite {
    func preferredComparison() -> LotLayer? {
        frames(.aerial).count > 1 ? .aerial : firstPair()
    }
}

struct LotBookmark: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.researchReduceMotion) private var quiet
    let site: LotSite
    let overlay: Bool

    var body: some View {
        let saved = book.has(site.id)
        RoundKey(title: saved ? "Remove bookmark for \(site.name)" : "Bookmark \(site.name)",
                 icon: saved ? "bookmark.fill" : "bookmark", active: saved, overlay: overlay) {
            book.toggle(site.id)
        }.accessibilityAddTraits(saved ? .isSelected : [])
            .keyframeAnimator(initialValue: CGFloat(1), trigger: saved) { [quiet] key, scale in
                key.scaleEffect(quiet ? 1 : scale)
            } keyframes: { _ in
                CubicKeyframe(Datum.Motion.bookmarkMin, duration: Datum.Motion.bookmarkDown)
                CubicKeyframe(Datum.Motion.bookmarkMax, duration: Datum.Motion.bookmarkUp)
                CubicKeyframe(1, duration: Datum.Motion.bookmarkSettle)
            }
    }
}
