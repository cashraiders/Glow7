import SwiftUI

enum ShelfOrder: String, CaseIterable, Identifiable {
    case curated = "Archive order", alphabetical = "Name", closing = "Last closed", age = "Oldest first", span = "Years in use"
    var id: String { rawValue }

    func symbol() -> String {
        switch self {
        case .curated: "square.grid.2x2"
        case .alphabetical: "textformat.abc"
        case .closing: "calendar"
        case .age: "clock"
        case .span: "hourglass"
        }
    }

    func arrange(_ records: [LotSite]) -> [LotSite] {
        switch self {
        case .curated: records
        case .alphabetical: records.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .closing: records.sorted { $0.closed > $1.closed }
        case .age: records.sorted { $0.opened < $1.opened }
        case .span: records.sorted { $0.span() > $1.span() }
        }
    }
}

struct ArchiveFilter: Equatable {
    var kind: LotKind?
    var status: LotStatus?
    var order: ShelfOrder = .curated
    var state: String?
    var plans = false
    var saved = false
    var user = false
    var search = ""

    func hasRules() -> Bool { status != nil || state != nil || plans || saved || user }
    func changesOrder() -> Bool { order != .curated }
    func isFocused() -> Bool { hasRules() || kind != nil || !search.trimmed().isEmpty }

    private func matcher(_ book: LotNotebook) -> (LotSite) -> Bool {
        let bookmarks = saved ? book.savedIDs : nil
        let words = search.searchWords()
        return { item in
            if let kind, item.kind != kind { return false }
            if let status, item.status != status { return false }
            if let state, item.state != state { return false }
            if plans && item.drawing == nil { return false }
            if let bookmarks, !bookmarks.contains(item.id) { return false }
            if user && !item.owned() { return false }
            return item.matches(words)
        }
    }

    func apply(_ items: [LotSite], book: LotNotebook) -> [LotSite] {
        order.arrange(isFocused() ? items.filter(matcher(book)) : items)
    }

    func count(_ items: [LotSite], book: LotNotebook) -> Int {
        isFocused() ? items.lazy.filter(matcher(book)).count : items.count
    }

    mutating func clearRules() {
        let term = search
        let type = kind
        self = ArchiveFilter(kind: type, search: term)
    }
}

@Observable final class ExploreModel {
    var filter = ArchiveFilter()
    var feature = 0
    var searching = false
    var filtering = false

    func spotlights(in archive: LotArchive) -> [LotSite] {
        archive.records(["central", "randall", "packard", "kings", "domino"])
    }

    func results(_ archive: LotArchive, _ book: LotNotebook) -> [LotSite] {
        let selection = filter.apply(archive.sites, book: book)
        guard showsFeatures() else { return selection }
        return arrangedByType(selection)
    }

    private func arrangedByType(_ sites: [LotSite]) -> [LotSite] {
        let priority = ["randall", "packard", "kings", "central", "metrocenter", "domino", "michigan", "northland", "astrodome"]
        return sites.sorted {
            (priority.firstIndex(of: $0.id) ?? priority.count) < (priority.firstIndex(of: $1.id) ?? priority.count)
        }
    }

    func choose(_ kind: LotKind?) { filter.kind = kind }
    func isSelected(_ kind: LotKind?) -> Bool { kind == filter.kind }
    func toggleSearch() {
        searching.toggle()
        if !searching { filter.search = "" }
    }
    func showFilters() { filtering = true }
    func clear() { filter = ArchiveFilter() }
    func apply(_ selection: ArchiveFilter) { filter = selection }
    func showsFeatures() -> Bool { !searching && !filter.isFocused() && !filter.changesOrder() }
}

struct ArchiveRefiner: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @State var draft: ArchiveFilter
    let apply: (ArchiveFilter) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sortOptions()
                    locationOptions()
                    switches()
                }.insets().padding(.vertical, 16)
            }.lotSurface()
                .navigationTitle("Refine archive")
                .toolbar { controls() }
                .safeAreaInset(edge: .bottom) { confirmButton() }
        }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
        ToolbarItem(placement: .confirmationAction) { Button("Reset", action: reset) }
    }
    private func sortOptions() -> some View {
        VStack(alignment: .leading) {
            Text("Sort by").eyebrow()
            VStack(spacing: 0) {
                ForEach(ShelfOrder.allCases) { order in sortButton(order) }
            }.plate()
        }
    }
    private func sortButton(_ order: ShelfOrder) -> some View {
        Button { draft.order = order } label: {
            GuideLine(icon: order.symbol(), title: order.rawValue, symbol: draft.order == order ? "checkmark" : "")
        }
    }
    private func locationOptions() -> some View {
        VStack(alignment: .leading) {
            Text("Site details").eyebrow()
            VStack {
                Picker("Status", selection: $draft.status) {
                    Text("Any status").tag(nil as LotStatus?)
                    ForEach(LotStatus.allCases) { item in Text(item.description()).tag(Optional(item)) }
                }
                Divider()
                Picker("State or region", selection: $draft.state) {
                    Text("All regions").tag(nil as String?)
                    ForEach(regions(), id: \.self) { item in Text(item).tag(Optional(item)) }
                }
            }.pickerStyle(.menu).padding(14).plate()
        }
    }
    private func regions() -> [String] {
        Set(archive.sites.map(\.state).filter { !$0.isEmpty }).sorted()
    }
    private func switches() -> some View {
        VStack(spacing: 15) {
            Toggle("Original floor plans", isOn: $draft.plans)
            Toggle("Bookmarked sites", isOn: $draft.saved)
            Toggle("My sites only", isOn: $draft.user)
        }.padding(16).plate()
    }
    private func confirmButton() -> some View {
        let count = draft.count(archive.sites, book: book)
        return Button(count == 1 ? "Show 1 site" : "Show \(count) sites", action: confirm)
            .buttonStyle(LotPrimaryStyle()).insets().padding(.vertical, 10).background(Ink.night)
    }
    private func reset() { draft.clearRules() }
    private func cancel() { dismiss() }
    private func confirm() { apply(draft); dismiss() }
}
