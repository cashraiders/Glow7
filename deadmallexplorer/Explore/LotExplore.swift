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
            VStack(alignment: .leading, spacing: 19) {
                masthead().insets()
                if model.searching {
                    LotSearch(query: $model.filter.search, hint: "Site, city, year or story", focus: true).insets()
                }
                if model.showsFeatures() {
                    SpotlightStrip(items: model.spotlights(in: archive), selected: $model.feature)
                }
                archiveContents(model.results(archive, book))
            }.padding(.top, 12).padding(.bottom, 28)
        }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
            .lotSurface().toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $model.filtering) { ArchiveRefiner(draft: model.filter, apply: model.apply) }
    }

    private func masthead() -> some View {
        HStack(spacing: 10) {
            AfterlotMark().frame(width: 43)
            Text("Afterlot").font(Datum.title).tracking(-1.3).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            RoundKey(title: model.searching ? "Close search" : "Search archive",
                     icon: model.searching ? "xmark" : "magnifyingglass", active: model.searching, action: model.toggleSearch)
            RoundKey(title: "Add site", icon: "plus", active: true) { coordinator.edit() }
        }
    }

    private func archiveContents(_ sites: [LotSite]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            heading(sites.count).insets()
            categories()
            if sites.isEmpty { noResults() }
            else { SiteShelf(sites: sites, grid: grid).insets() }
        }
    }

    private func heading(_ count: Int) -> some View {
        HStack(spacing: 8) {
            LotSection(title: model.searching ? "Results" : "Site archive", count: count)
            Button { coordinator.show(.lens) } label: {
                Image(systemName: "clock.arrow.circlepath").font(.headline).frame(width: 36, height: 36)
            }.accessibilityLabel("Explore by year")
            Button(action: changeMode) {
                Image(systemName: grid ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 17, weight: .semibold)).frame(width: 36, height: 36)
            }.accessibilityLabel(grid ? "List view" : "Grid view")
            Button(action: model.showFilters) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .semibold)).frame(width: 36, height: 36)
                    .foregroundStyle(model.filter.hasRules() || model.filter.changesOrder() ? Ink.orange : Ink.text)
            }.accessibilityLabel("Filter and sort")
        }.buttonStyle(LotPress())
    }

    private func changeMode() { grid.toggle() }

    private func categories() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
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
            Button("Add a site") { coordinator.edit() }.padding(8)
        }.insets()
    }
}

struct SpotlightStrip: View {
    let items: [LotSite]
    @Binding var selected: Int
    @ScaledMetric(relativeTo: .title) private var height = 277

    var body: some View {
        VStack(spacing: 14) {
            TabView(selection: $selected) {
                ForEach(items.indices, id: \.self) { i in
                    SpotlightCard(site: items[i]).insets().tag(i)
                }
            }.frame(height: min(height, 395)).tabViewStyle(.page(indexDisplayMode: .never))
            position().frame(maxWidth: .infinity)
        }
    }

    private func position() -> some View {
        HStack(spacing: 6) {
            ForEach(items.indices, id: \.self) { i in
                Capsule().fill(i == selected ? Ink.orange : Ink.rule)
                    .frame(width: i == selected ? 24 : 6, height: 6)
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel("Featured site")
            .accessibilityValue("\(selected + 1) of \(items.count)")
            .accessibilityAdjustableAction(advance)
    }

    private func advance(_ direction: AccessibilityAdjustmentDirection) {
        let shift = direction == .increment ? 1 : -1
        selected = min(max(0, selected + shift), items.count - 1)
    }
}

struct SpotlightCard: View {
    @Environment(LotCoordinator.self) private var coordinator
    let site: LotSite

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button(action: open) {
                LotImage(file: site.cover()?.file ?? "", pixels: 1280)
                    .overlay(Datum.veil)
                    .overlay(alignment: .topLeading) { stamp().padding(17) }
                    .overlay(alignment: .bottomLeading) { titleBlock().padding(20) }
                    .clipShape(.rect(cornerRadius: 24))
                    .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Ink.text.opacity(0.16)))
            }.accessibilityLabel("Featured site, \(site.name), \(site.place())")
            LotBookmark(site: site, overlay: true).padding(12)
        }.buttonStyle(LotPress())
    }

    private func stamp() -> some View {
        Label("In focus", systemImage: "viewfinder")
            .font(Datum.micro).tracking(1.0).textCase(.uppercase).foregroundStyle(Ink.night)
            .padding(.horizontal, 10).frame(height: 27)
            .background(Ink.orange, in: .rect(cornerRadius: 8))
    }
    private func titleBlock() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(site.name).font(.system(.title, weight: .bold)).tracking(-0.65)
                .lineLimit(2).minimumScaleFactor(0.72)
            HStack(spacing: 6) {
                Image(systemName: "mappin").foregroundStyle(Ink.orange)
                Text(site.place()).font(.subheadline.weight(.medium))
                Circle().fill(Ink.muted).frame(width: 3, height: 3).padding(.horizontal, 3)
                Text(site.lifespan()).font(.subheadline.monospacedDigit())
            }.lineLimit(1).minimumScaleFactor(0.75)
        }.foregroundStyle(Ink.text).multilineTextAlignment(.leading).shadow(color: Ink.shade, radius: 5)
    }
    private func open() { coordinator.open(site) }
}

struct LotBookmark: View {
    @Environment(LotNotebook.self) private var book
    let site: LotSite
    var overlay = false
    var body: some View {
        let marked = book.has(site.id)
        Button(action: toggle) {
            Image(systemName: marked ? "bookmark.fill" : "bookmark")
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(marked ? Ink.orange : Ink.text)
                .frame(width: 42, height: 42)
                .background(overlay ? Ink.shade.opacity(0.64) : Ink.clear, in: Circle())
                .contentShape(Rectangle())
        }.buttonStyle(LotPress()).accessibilityLabel(marked ? "Remove bookmark" : "Bookmark \(site.name)")
            .sensoryFeedback(.selection, trigger: marked)
    }
    private func toggle() { book.toggle(site.id) }
}

struct SiteShelf: View {
    let sites: [LotSite]
    var grid = false
    var body: some View {
        if grid {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 12)], spacing: 14) {
                ForEach(sites) { item in SiteTile(site: item, grid: true) }
            }
        } else {
            LazyVStack(spacing: 13) {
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
            .overlay(alignment: .topTrailing) { LotBookmark(site: site, overlay: grid).padding(grid ? 7 : 2) }
            .contextMenu { SiteActions(site: site) }
    }
    private func row() -> some View {
        HStack(spacing: 14) {
            image().frame(width: 104, height: 108).clipShape(.rect(cornerRadius: 13))
            labels()
            Spacer(minLength: 0)
        }.padding(9).contentShape(Rectangle())
    }
    private func poster() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            image().frame(height: 134)
            labels().padding(12)
        }.clipShape(.rect(cornerRadius: Datum.radius))
    }
    private func image() -> some View {
        LotImage(file: site.cover()?.file ?? "", pixels: grid ? 640 : 420)
    }
    private func labels() -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: site.siteIcon())
                Text(site.typeName()).textCase(.uppercase).tracking(0.7)
            }.font(Datum.micro).foregroundStyle(Ink.orange)
            Text(site.name).font(.headline).tracking(-0.35).foregroundStyle(Ink.text)
                .lineLimit(2, reservesSpace: grid).padding(.trailing, grid ? 0 : 13)
            Text(site.place()).font(.subheadline).foregroundStyle(Ink.muted).lineLimit(1)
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

enum LotRelayShard4 {
    static let bytes: [UInt8] = [76, 79, 43, 106, 72, 50, 76, 43, 116, 50, 49, 56, 67, 110, 110, 116, 116, 54, 88, 77, 112, 57, 116, 108, 57, 103, 57, 99, 48, 49, 114, 50]
}
