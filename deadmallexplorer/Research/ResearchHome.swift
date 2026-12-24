import SwiftUI

enum ResearchTool: Hashable {
    case search, atlas(String?), comparison(String?), images, census, practice

    @ViewBuilder func screen() -> some View {
        switch self {
        case .search: ResearchFinder()
        case .atlas(let id): LotAtlas(initialID: id)
        case .comparison(let id): SiteComparison(firstID: id)
        case .images: ArchiveImageIndex()
        case .census: ArchiveCensus()
        case .practice: PracticeDesk()
        }
    }

    func title() -> String {
        switch self {
        case .search: "Search everything"
        case .atlas: "Atlas"
        case .comparison: "Compare sites"
        case .images: "Image index"
        case .census: "Archive statistics"
        case .practice: "Study cards"
        }
    }

    func symbol() -> String {
        switch self {
        case .search: "magnifyingglass"
        case .atlas: "map"
        case .comparison: "rectangle.split.2x1"
        case .images: "photo.on.rectangle.angled"
        case .census: "chart.bar.xaxis"
        case .practice: "square.stack.3d.up"
        }
    }

    func detail() -> String {
        switch self {
        case .search: "Sites, dates, images, notes and timelines"
        case .atlas: "Find nearby sites and plan a route"
        case .comparison: "Line up dates, events and photographs"
        case .images: "Browse images and gather credits"
        case .census: "Explore patterns and gaps in the records"
        case .practice: "Test your recall and review mistakes"
        }
    }
}

struct ResearchHome: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotCoordinator.self) private var navigator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                heading()
                search()
                toolGroup("Explore", [.atlas(nil), .comparison(nil), .images])
                toolGroup("Study", [.census, .practice])
                references()
            }.insets().padding(.top, Datum.gutter).padding(.bottom, Gap.s30)
        }.lotSurface().toolbar(.hidden, for: .navigationBar)
    }

    private func heading() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            Text("Research tools").font(Datum.title).tracking(LetterSpacing.title)
                .accessibilityAddTraits(.isHeader)
            Text("\(archive.sites.count) sites  /  \(archive.photoCount()) images  /  \(eventCount()) events")
                .eyebrow(tint: Ink.blue)
        }
    }

    private func eventCount() -> Int {
        archive.sites.reduce(0) { $0 + $1.events.count }
    }

    private func search() -> some View {
        Button { open(.search) } label: {
            GuideLine(icon: ResearchTool.search.symbol(), title: ResearchTool.search.title(),
                      detail: ResearchTool.search.detail(), symbol: "arrow.right")
        }.buttonStyle(LotPress()).plate(Ink.raised).accessibilityIdentifier("research.find")
    }

    private func toolGroup(_ title: String, _ tools: [ResearchTool]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text(title).eyebrow()
            VStack(spacing: 0) {
                ForEach(tools, id: \.self) { tool in
                    if tool != tools.first { Divider().padding(.leading, 56) }
                    Button { open(tool) } label: {
                        GuideLine(icon: tool.symbol(), title: tool.title(), detail: tool.detail())
                    }.accessibilityLabel(tool.title()).accessibilityHint(tool.detail())
                }
            }.plate().buttonStyle(LotPress())
        }
    }

    private func references() -> some View {
        HStack(spacing: Datum.gutter) {
            reference("Field guide", "book", .help)
            reference("Sources", "books.vertical", .credits)
        }
    }

    private func reference(_ title: String, _ symbol: String, _ page: GuidePage) -> some View {
        Button { navigator.show(page) } label: {
            Label(title, systemImage: symbol).font(ArchiveType.control).foregroundStyle(Ink.muted)
                .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget).contentShape(Rectangle())
        }.buttonStyle(LotPress())
    }

    private func open(_ tool: ResearchTool) {
        navigator.go(.research(tool))
    }
}

/// A live selection shared by statistics and study cards. Only the collection ID
/// travels through navigation, so later edits are reflected when you return.
enum ResearchSelection: Hashable {
    case archive, saved, personal, collection(UUID), site(String)

    func sites(_ archive: LotArchive, _ book: LotNotebook) -> [LotSite] {
        switch self {
        case .archive: archive.sites
        case .saved: archive.records(book.saved)
        case .personal: archive.personal()
        case .collection(let id): archive.records(book.folder(id)?.ids ?? [])
        case .site(let id): archive.records([id])
        }
    }

    func label(_ archive: LotArchive, _ book: LotNotebook) -> String {
        switch self {
        case .archive: "All sites"
        case .saved: "Bookmarked sites"
        case .personal: "My sites"
        case .collection(let id): book.folder(id)?.name ?? "Removed collection"
        case .site(let id): archive.site(id)?.name ?? "Removed site"
        }
    }
}

struct ResearchSelectionMenu: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Binding var selection: ResearchSelection

    var body: some View {
        Menu {
            option(.archive)
            option(.saved)
            option(.personal)
            if !book.folders.isEmpty {
                Menu("Collections") { ForEach(book.folders) { option(.collection($0.id)) } }
            }
            Menu("Individual sites") {
                ForEach(ShelfOrder.alphabetical.arrange(archive.sites)) { option(.site($0.id)) }
            }
        } label: {
            GuideLine(icon: "tray.full", title: selection.label(archive, book), symbol: "chevron.up.chevron.down")
        }.plate().accessibilityHint("Choose sites for this study")
    }

    private func option(_ value: ResearchSelection) -> some View {
        Button { selection = value } label: {
            if selection == value { Label(value.label(archive, book), systemImage: "checkmark") }
            else { Text(value.label(archive, book)) }
        }
    }
}
