import SwiftUI

enum ComparisonPage: String, CaseIterable {
    case overview = "Overview", dates = "Events", images = "Images", sources = "Sources", metrics = "Measures"

    func symbol() -> String {
        switch self {
        case .overview: "rectangle.split.2x1"
        case .dates: "calendar"
        case .images: "photo.on.rectangle"
        case .sources: "books.vertical"
        case .metrics: "chart.bar"
        }
    }

    func usesAlignment() -> Bool { self == .overview || self == .dates || self == .images }
}

struct SiteComparison: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(LotCoordinator.self) private var navigator
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selection: ComparisonSelection
    @State private var choosing: ComparisonSide?
    @State private var page = ComparisonPage.overview
    @State private var axis = ComparisonAxis.calendar
    @State private var mark: Int?
    @State private var creating = false
    @State private var reporting = false

    init(firstID: String? = nil) {
        _selection = State(initialValue: ComparisonSelection(firstID: firstID))
    }

    var body: some View {
        Group {
            if let pair = selection.resolve(in: archive.sites) {
                comparison(pair)
            } else {
                LotHint(icon: "rectangle.split.2x1", headline: "Choose two sites",
                        detail: "Add another site to the archive to compare records.")
            }
        }.lotSurface().navigationTitle("Compare sites")
    }

    private func comparison(_ pair: PairAnalysis) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Gap.s16) {
                    selectors(pair).insets().id("pair")
                    pages()
                    if page.usesAlignment() { alignment().insets() }
                    section(pair, reader: reader).insets().id([pair.a.id, pair.b.id])
                }.padding(.top, Datum.gutter).padding(.bottom, Gap.s30)
            }
            .scrollDismissesKeyboard(.immediately)
            .toolbar { actions(pair) }
            .sheet(item: $choosing) { side in chooser(pair, side) }
            .sheet(isPresented: $creating) { ComparisonCollection(pair: pair) }
            .sheet(isPresented: $reporting) { ComparisonReportEditor(pair: pair) }
            .onAppear { selection.select(pair) }
        }
    }

    @ToolbarContentBuilder private func actions(_ pair: PairAnalysis) -> some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button("Swap sites", systemImage: "arrow.left.arrow.right") { selection.swap(pair) }
            Menu {
                Button("Create comparison report", systemImage: "doc.text") { reporting = true }
                Button("Save pair as collection", systemImage: "folder.badge.plus") { creating = true }
                if !savedPairs().isEmpty { savedMenu() }
                ForEach(ComparisonSide.allCases) { side in
                    siteActions(pair, site: pair.site(on: side))
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Comparison actions")
        }
    }

    private func siteActions(_ pair: PairAnalysis, site: LotSite) -> some View {
        Menu(pair.title(for: site)) {
            Button("Open site", systemImage: site.siteIcon()) { navigator.open(site) }
            Button("Write note", systemImage: "square.and.pencil") { navigator.annotate(site) }
            Button("Build timeline", systemImage: "calendar.badge.plus") { navigator.build(site) }
            if !site.withDrawings().isEmpty {
                Button("Image archive", systemImage: "photo") { navigator.openGallery(site) }
            }
        }
    }

    private func savedPairs() -> [LotFolder] {
        book.folders.filter { folder in
            folder.ids.count == 2 && folder.ids.first != folder.ids.last && archive.records(folder.ids).count == 2
        }
    }

    private func savedMenu() -> some View {
        Menu("Two-site collections", systemImage: "folder") {
            ForEach(savedPairs()) { folder in
                Button(folder.name) {
                    selection = ComparisonSelection(firstID: folder.ids.first, secondID: folder.ids.last)
                    mark = nil
                }
            }
        }
    }

    private func chooser(_ pair: PairAnalysis, _ side: ComparisonSide) -> some View {
        ComparisonChooser(pair: pair, side: side) { next in
            if pair.site(on: side).id != next.id {
                selection.select(pair.replacing(side, with: next))
                mark = nil
            }
        }
    }

    private func selectors(_ pair: PairAnalysis) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Datum.gutter))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Datum.gutter))
        return layout {
            ForEach(ComparisonSide.allCases) { side in
                selector(side, site: pair.site(on: side))
            }
        }
    }

    private func selector(_ side: ComparisonSide, site: LotSite) -> some View {
        Button { choosing = side } label: {
            VStack(alignment: .leading, spacing: Gap.s8) {
                banner(side, site)
                Text(site.name).font(ArchiveType.headline).multilineTextAlignment(.leading)
                    .lineLimit(typeSize.isAccessibilitySize ? 12 : 2, reservesSpace: !typeSize.isAccessibilitySize)
                    .padding(.horizontal, Gap.s10)
                Text(site.lifespan()).font(Datum.label).foregroundStyle(side.color())
                    .padding(.horizontal, Gap.s10).padding(.bottom, Datum.gutter)
            }.plate().clipShape(.rect(cornerRadius: Datum.radius))
        }.buttonStyle(LotPress())
            .accessibilityLabel("Change site \(side.rawValue), \(site.name), \(site.place())")
            .accessibilityIdentifier("comparison.choose.\(side.rawValue)")
    }

    private func banner(_ side: ComparisonSide, _ site: LotSite) -> some View {
        LotImage(file: site.cover()?.file ?? "", pixels: 420)
            .frame(height: 76)
            .overlay(Datum.veil)
            .overlay(alignment: .topLeading) { side.marker().padding(Gap.s9) }
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "chevron.up.chevron.down").font(ArchiveType.detailBold)
                    .padding(Gap.s8).background(Ink.shade.opacity(0.7), in: Circle()).padding(Gap.s7)
            }
    }

    private func pages() -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Gap.s8) {
                    ForEach(ComparisonPage.allCases, id: \.self) { item in
                        Button { page = item } label: {
                            LotChip(title: item.rawValue, icon: item.symbol(), selected: item == page)
                        }.buttonStyle(LotPress()).id(item)
                    }
                }.insets()
            }.scrollIndicators(.hidden)
                .onChange(of: page) { _, next in reader.scrollTo(next, anchor: .center) }
        }
    }

    private func alignment() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Align by").eyebrow()
            StudyModes(options: ComparisonAxis.allCases, selection: $axis) { $0.rawValue }
            Text(axis.explanation()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }.onChange(of: axis) { _, _ in mark = nil }
    }

    @ViewBuilder private func section(_ pair: PairAnalysis, reader: ScrollViewProxy) -> some View {
        switch page {
        case .overview:
            ComparisonOverview(scale: ComparisonScale(pair, axis: axis), mark: $mark)
        case .dates:
            ComparisonTimeline(pair: pair, axis: axis) { date in
                inspect(date, using: reader)
            }
        case .images:
            ComparisonImages(pair: pair, axis: axis, mark: mark)
        case .sources:
            ComparisonSources(pair: pair)
        case .metrics:
            ComparisonMeasures(pair: pair, archive: archive.sites) { site, side in
                selection.select(pair.replacing(side, with: site))
                inspect(nil, using: reader)
            }
        }
    }

    private func inspect(_ value: Int?, using reader: ScrollViewProxy) {
        mark = value
        page = .overview
        reader.scrollTo("pair", anchor: .top)
    }
}

private struct ComparisonCollection: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    let pair: PairAnalysis
    @State private var title: String
    @State private var failed = false
    private let id = UUID()

    init(pair: PairAnalysis) {
        self.pair = pair
        _title = State(initialValue: pair.collectionName())
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s16) {
                    Text("Collection name").eyebrow()
                    TextField("Name this pair", text: $title).padding(Gap.s15).plate()
                    explanation()
                    ForEach([pair.a, pair.b]) { site in
                        HStack { pair.side(of: site).marker(); Text(site.name).font(ArchiveType.control) }
                    }
                    Button("Create collection", action: save).buttonStyle(LotPrimaryStyle()).disabled(!valid())
                }.insets().padding(.vertical, Gap.s16)
            }.lotSurface().navigationTitle("Save pair")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }.tint(Ink.orange).presentationDetents([.medium, .large])
    }

    @ViewBuilder private func explanation() -> some View {
        if failed {
            Text("Couldn’t save. Check device storage and try again.").foregroundStyle(Ink.red)
        } else if !title.trimmed().isEmpty && !valid() {
            Text(title.trimmed().count > 65 ? "Keep the name within 65 characters." : "This name is taken.").foregroundStyle(Ink.red)
        } else {
            Text("Reopen a two-site collection from the comparison menu. It also appears in Library.")
                .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }
    }

    private func valid() -> Bool {
        title.trimmed().count <= 65 && book.uniqueName(title, excluding: id)
    }

    private func save() {
        guard valid() else { return }
        let folder = LotFolder(id: id, name: title.trimmed(), symbol: "rectangle.split.2x1", ids: [pair.a.id, pair.b.id])
        if book.storeFolder(folder) { dismiss() }
        else { failed = true }
    }
}
