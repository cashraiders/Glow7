import SwiftUI

enum ChronicleFacet: String, CaseIterable {
    case all = "All events"
    case records = "All site records"
    case edits = "Edited records"
    case notes = "My notes"
    case proposals = "Proposals"

    func includes(_ item: ChronicleEntry) -> Bool {
        switch self {
        case .all: true
        case .records: item.citation != nil
        case .edits: item.hasEdits()
        case .notes: item.citation == nil && !item.proposal
        case .proposals: item.proposal
        }
    }
}

struct ChronicleScope: Equatable {
    var search = ""
    var firstYear: Int?
    var lastYear: Int?
    var category = ChronicleFacet.all
    var site: String?
    var imagesOnly = false

    func active() -> Bool {
        self != Self()
    }

    func apply(to book: ChronicleVolume, in archive: LotArchive) -> ChronicleVolume {
        guard active() else { return book }
        var result = book
        result.entries = matches(book, in: archive)
        return result
    }

    func matches(_ book: ChronicleVolume, in archive: LotArchive) -> [ChronicleEntry] {
        guard active() else { return book.entries }
        let term = search.trimmed()
        var query = ChronicleQuery(term)
        return book.entries.filter {
            inRange($0.year) && category.includes($0)
                && (site == nil || $0.siteID == site)
                && (!imagesOnly || $0.availablePhoto(in: archive) != nil)
                && (term.isEmpty || query.includes($0))
        }
    }

    private func inRange(_ year: Int) -> Bool {
        year >= (firstYear ?? Int.min) && year <= (lastYear ?? Int.max)
    }

    mutating func begin(_ year: Int?) {
        firstYear = year
        if let year, let lastYear, year > lastYear { self.lastYear = year }
    }

    mutating func end(_ year: Int?) {
        lastYear = year
        if let year, let firstYear, year < firstYear { self.firstYear = year }
    }

    func descriptor(_ book: ChronicleVolume) -> String {
        var labels = [search.trimmed()]
        if category != .all { labels.append(category.rawValue) }
        if imagesOnly { labels.append("With images") }
        if let name = selectedSite(book) { labels.append(name) }
        if firstYear != nil || lastYear != nil { labels.append(period()) }
        return labels.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    func selectedSite(_ book: ChronicleVolume) -> String? {
        guard let site else { return nil }
        return book.entries.first { $0.siteID == site }?.siteName ?? "Removed site"
    }

    private func period() -> String {
        if let firstYear, let lastYear {
            return firstYear == lastYear ? String(firstYear) : "\(firstYear)–\(lastYear)"
        }
        if let firstYear { return "From \(firstYear)" }
        return lastYear.map { "Through \($0)" } ?? ""
    }

    func normalized() -> Self {
        var result = self
        result.search = search.trimmed()
        return result
    }
}

struct ChronicleRefinement: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LotArchive.self) private var archive
    @State private var draft: ChronicleScope
    @Binding private var scope: ChronicleScope
    private let book: ChronicleVolume

    init(book: ChronicleVolume, scope: Binding<ChronicleScope>) {
        self.book = book
        _scope = scope
        _draft = State(initialValue: scope.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s22) {
                    LotSearch(query: $draft.search, hint: "Find a title, year or note")
                    years()
                    options()
                    preview()
                }.insets().padding(.vertical, Gap.s16)
            }
            .scrollDismissesKeyboard(.interactively)
            .lotSurface().navigationTitle("Filter events")
            .toolbar { controls() }
        }
        .tint(Ink.orange)
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
            if draft.active() { Button("Reset", action: clearFilters) }
        }
    }

    private func clearFilters() { draft = ChronicleScope() }

    private func years() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Year range").eyebrow()
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.s10) { endpoints() }
                VStack(spacing: Gap.s10) { endpoints() }
            }
        }
    }

    @ViewBuilder private func endpoints() -> some View {
        yearSelector("From", value: draft.firstYear) { draft.begin($0) }
        yearSelector("Through", value: draft.lastYear) { draft.end($0) }
    }

    private func yearSelector(_ name: String, value: Int?, update: @escaping (Int?) -> Void) -> some View {
        Menu {
            option("Any year", selected: value == nil) { update(nil) }
            ForEach(sortedYears(), id: \.self) { year in
                option(String(year), selected: value == year) { update(year) }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(name).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                    Text(value.map(String.init) ?? "Any year").font(ArchiveType.headline).foregroundStyle(Ink.text)
                }.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: Gap.s4)
                Image(systemName: "chevron.up.chevron.down").font(ArchiveType.detailBold)
            }.padding(Gap.s14).plate(radius: Corner.r14)
        }
    }

    private func sortedYears() -> [Int] {
        Set(book.entries.map(\.year)).sorted()
    }

    private func option(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if selected { Label(title, systemImage: "checkmark") }
            else { Text(title) }
        }
    }

    private func options() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("Include").eyebrow()
            categoryPicker()
            if !siteIDs().isEmpty { sitePicker() }
            Toggle(isOn: $draft.imagesOnly) {
                Label("With images only", systemImage: "photo")
            }
            .padding(Gap.s16).plate(radius: Corner.r14)
        }
    }

    private func categoryPicker() -> some View {
        Menu {
            Picker("Event type", selection: $draft.category) {
                ForEach(ChronicleFacet.allCases, id: \.self) { category in
                    Text(category.rawValue).tag(category)
                }
            }
        } label: {
            GuideLine(icon: "list.bullet", title: draft.category.rawValue, symbol: "chevron.up.chevron.down").plate(radius: Corner.r14)
        }
    }

    private func siteIDs() -> [String] {
        var seen = Set<String>()
        return book.entries.compactMap(\.siteID).filter { seen.insert($0).inserted }
    }

    private func siteName(_ id: String) -> String {
        book.entries.first { $0.siteID == id }?.siteName ?? "Removed site"
    }

    private func sitePicker() -> some View {
        Menu {
            option("All sites", selected: draft.site == nil) { draft.site = nil }
            ForEach(siteIDs(), id: \.self) { id in
                option(siteName(id), selected: draft.site == id) { draft.site = id }
            }
        } label: {
            GuideLine(icon: "building.2", title: draft.selectedSite(book) ?? "All sites",
                      symbol: "chevron.up.chevron.down").plate(radius: Corner.r14)
        }
    }

    private func preview() -> some View {
        let count = draft.matches(book, in: archive).count
        return VStack(alignment: .leading, spacing: Gap.s14) {
            Text(count == 0 ? "No events match. Change the range or reset the filters."
                 : "Sharing and CSV export include only the selected events. Your saved timeline stays intact.")
                .font(ArchiveType.detail).foregroundStyle(count == 0 ? Ink.red : Ink.muted)
            Button("Show \(ChronicleWords.events(count))", action: apply)
                .buttonStyle(LotPrimaryStyle()).disabled(count == 0)
        }
    }

    private func apply() {
        scope = draft.normalized()
        dismiss()
    }
}
