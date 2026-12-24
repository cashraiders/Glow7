import SwiftUI

struct ResearchFinder: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(ChronicleLedger.self) private var ledger
    @State private var query = ResearchQuery()
    @State private var records = [ResearchRecord]()
    @State private var revision = 0
    @State private var results: ResearchResults?
    @State private var refining = false
    @State private var saving: SavedResearchQuery?
    @State private var removing: SavedResearchQuery?
    @State private var grouping = false
    @State private var reading = false

    private struct Request: Equatable {
        let query: ResearchQuery
        let revision: Int
        let bookmarks: Set<String>
    }

    var body: some View {
        let request = Request(query: query, revision: revision, bookmarks: book.savedIDs)
        VStack(spacing: Gap.s10) {
            input().insets()
            if let results {
                categories(results)
                contents(results)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(.top, Gap.s9).lotSurface().navigationTitle("Search everything")
            .toolbar { actions() }
            .sheet(isPresented: $refining) { ResearchFilters(query: query, apply: use) }
            .sheet(item: $saving) { SearchNameEditor(draft: $0) }
            .sheet(isPresented: $grouping) { FolderEditor(folder: nil, adding: nil, suggestedIDs: siteIDs()) }
            .sheet(isPresented: $reading) { if let results { ResearchReadingList(results: results) } }
            .confirmationDialog("Delete this saved search?", isPresented: confirmingRemoval(), titleVisibility: .visible,
                                presenting: removing) { search in
                Button("Delete search", role: .destructive) { book.removeSearch(search.id) }
            }
            .onAppear(perform: rebuild)
            .onChange(of: archive.sites) { rebuild() }
            .onChange(of: book.notes) { rebuild() }
            .onChange(of: book.folders) { rebuild() }
            .onChange(of: ledger.revision) { rebuild() }
            .task(id: request) { await find(request) }
    }

    private func rebuild() {
        records = ResearchIndex(archive: archive, book: book, ledger: ledger).build()
        revision += 1
    }

    private func find(_ request: Request) async {
        results = nil
        do {
            if !request.query.text.isEmpty { try await Task.sleep(for: .milliseconds(130)) }
            let matches = try await ResearchResults.search(records, query: request.query, bookmarks: request.bookmarks)
            try Task.checkCancellation()
            results = matches
        } catch { /* A newer request superseded this one. */ }
    }

    private func input() -> some View {
        HStack(spacing: Gap.s8) {
            LotSearch(query: $query.text, hint: "Search the archive and library")
            RoundKey(title: "Search filters", icon: "slider.horizontal.3", active: query.hasFilters()) { refining = true }
        }
    }

    @ToolbarContentBuilder private func actions() -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button("Save search", systemImage: "bookmark", action: save).disabled(query.browsing())
                if !book.searches.isEmpty { savedMenu() }
                Button("Review and share results", systemImage: "square.and.arrow.up") { reading = true }
                    .disabled(results?.hits.isEmpty != false || query.browsing())
                Button("Collect matching sites", systemImage: "folder.badge.plus") { grouping = true }
                    .disabled(siteIDs().isEmpty || query.browsing())
                Button("Reset search", systemImage: "arrow.counterclockwise", action: reset)
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("Search options")
        }
    }

    private func savedMenu() -> some View {
        Menu("Saved searches", systemImage: "bookmark.fill") {
            ForEach(book.searches) { item in Button(item.name) { use(item.query) } }
        }
    }

    private func categories(_ matches: ResearchResults) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Gap.s8) {
                    chip(nil, matches)
                    ForEach(ResearchCategory.allCases) { chip($0, matches) }
                }.insets()
            }.scrollIndicators(.hidden)
                .onAppear { reader.scrollTo(query.category?.id ?? "All", anchor: .center) }
        }
    }

    private func chip(_ category: ResearchCategory?, _ matches: ResearchResults) -> some View {
        let title = category?.rawValue ?? "All"
        let count = matches.count(category)
        return Button { query.category = category } label: {
            LotChip(title: "\(title) · \(count)", icon: category?.symbol(), selected: query.category == category)
        }.buttonStyle(LotPress()).id(title).accessibilityLabel(title).accessibilityValue(String(count))
    }

    private func contents(_ matches: ResearchResults) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Datum.gutter) {
                if query.browsing() { suggestions() }
                else {
                    if query.hasFilters() { filterSummary() }
                    resultHeading(matches.hits.count)
                    if matches.hits.isEmpty { noMatches() }
                    ForEach(matches.hits) { hit in
                        ResearchResultRow(record: hit.record, terms: matches.terms)
                    }
                }
            }.insets().padding(.vertical, Gap.s14)
        }.scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private func suggestions() -> some View {
        if !book.searches.isEmpty {
            LotSection(title: "Saved searches", count: book.searches.count)
            ForEach(book.searches) { savedRow($0) }
        }
        Text("Find a phrase").eyebrow(tint: Ink.blue).padding(.top, Gap.s8)
        Text("Use quotes to keep words together. Put a minus sign before a word or phrase to exclude it.")
            .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        example("“waiting room”", query: ResearchQuery(text: "\"waiting room\""))
        example("Detroit without Packard", query: ResearchQuery(text: "Detroit -Packard"))
        example("Events in the 1970s", query: ResearchQuery(category: .events, from: 1970, through: 1979))
    }

    private func example(_ title: String, query: ResearchQuery) -> some View {
        Button { use(query) } label: {
            GuideLine(icon: "magnifyingglass", title: title, symbol: "arrow.up.left")
        }.buttonStyle(LotPress()).plate()
    }

    private func savedRow(_ item: SavedResearchQuery) -> some View {
        HStack(spacing: 0) {
            Button { use(item.query) } label: {
                GuideLine(icon: "bookmark.fill", title: item.name, detail: describe(item.query), symbol: "")
            }.buttonStyle(LotPress())
            Menu {
                Button("Rename", systemImage: "pencil") { saving = item }
                Button("Delete search", systemImage: "trash", role: .destructive) { removing = item }
            } label: {
                Image(systemName: "ellipsis").frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
            }.accessibilityLabel("Options for \(item.name)")
        }.plate()
    }

    private func filterSummary() -> some View {
        HStack {
            Button(describe(query)) { refining = true }
                .font(ArchiveType.detailStrong).multilineTextAlignment(.leading)
            Spacer()
            Button("Clear filters") { query.resetFilters() }.font(ArchiveType.detail)
        }
    }

    private func resultHeading(_ count: Int) -> some View {
        HStack {
            LotSection(title: "Results", count: count)
            Menu {
                Picker("Sort by", selection: $query.order) {
                    ForEach(ResearchOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Label(query.order.rawValue, systemImage: "arrow.up.arrow.down").font(ArchiveType.detailStrong)
            }
        }
    }

    private func noMatches() -> some View {
        VStack {
            LotHint(icon: "magnifyingglass", headline: "No matches", detail: "Try a shorter phrase or include other types of records.")
            Button("Reset search", action: reset)
        }
    }

    private func siteIDs() -> [String] {
        results?.relatedSites(in: archive.sites).map(\.id) ?? []
    }

    private func describe(_ value: ResearchQuery) -> String {
        value.summary(siteName: value.siteID.flatMap(archive.site)?.name)
    }

    private func save() {
        saving = SavedResearchQuery(name: String(describe(query).prefix(65)), query: query)
    }

    private func confirmingRemoval() -> Binding<Bool> {
        Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })
    }

    private func reset() { use(ResearchQuery()) }
    private func use(_ next: ResearchQuery) {
        query = next
        refining = false
    }
}
