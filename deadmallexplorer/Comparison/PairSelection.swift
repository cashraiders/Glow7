import SwiftUI

enum ComparisonSide: String, CaseIterable, Identifiable {
    case first = "A", second = "B"
    var id: String { rawValue }

    func color() -> Color { self == .first ? Ink.mint : Ink.blue }

    func marker() -> some View {
        Text(rawValue).font(Datum.label).foregroundStyle(Ink.night)
            .frame(width: 23, height: 23).background(color(), in: Circle())
    }
}

extension PairAnalysis {
    func site(on side: ComparisonSide) -> LotSite { side == .first ? a : b }

    func counterpart(of site: LotSite) -> LotSite { site.id == a.id ? b : a }

    func side(of site: LotSite) -> ComparisonSide { site.id == a.id ? .first : .second }

    func title(for site: LotSite) -> String { "\(side(of: site).rawValue) · \(site.name)" }

    func replacing(_ side: ComparisonSide, with site: LotSite) -> PairAnalysis {
        let other = counterpart(of: self.site(on: side))
        if other.id == site.id { return PairAnalysis(a: b, b: a) }
        return side == .first ? PairAnalysis(a: site, b: b) : PairAnalysis(a: a, b: site)
    }

    /// Two milestones in a single year do not resolve the order of events
    /// within that year. Only describe a definite gap when years differ.
    func sharedUse() -> String {
        guard gap() > 0 || (a.span() > 0 && b.span() > 0) else {
            return "A site opened and closed in one calendar year. The dates don’t establish how long the two were in use together."
        }
        return overlapText()
    }

    func durationReading() -> String {
        if a.span() == 0 && b.span() == 0 { return "Both sites closed in their opening years." }
        if a.span() == 0 || b.span() == 0 {
            let shorter = a.span() == 0 ? a : b
            return "\(shorter.name) closed in its opening year."
        }
        return durationText()
    }

    func spanLabel(_ site: LotSite) -> String {
        site.span() == 0 ? "Under a year" : years(site.span())
    }

    func closingText() -> String {
        let difference = abs(a.closed - b.closed)
        if difference == 0 { return "Both ended their original use in \(a.closed)." }
        let earlier = a.closed < b.closed ? a : b
        return "\(earlier.name) ended its original use \(years(difference)) earlier."
    }

    func overlapShare(for site: LotSite) -> String {
        guard site.span() > 0 else { return "Overlap unknown" }
        let fraction = Double(sharedYears()) / Double(site.span())
        return fraction.formatted(.percent.precision(.fractionLength(0...1))) + " in common"
    }

    func collectionName() -> String {
        let limit = 31
        return "\(a.name.prefix(limit)) & \(b.name.prefix(limit))"
    }
}

struct ComparisonSelection {
    var firstID: String?
    var secondID: String?

    /// Resolve against the live archive on every visit. Editing a personal record
    /// elsewhere must not leave the comparison with stale images or a deleted ID.
    func resolve(in sites: [LotSite]) -> PairAnalysis? {
        guard let first = sites.first(where: { $0.id == firstID }) ?? sites.first else { return nil }
        if let second = sites.first(where: { $0.id == secondID && $0.id != first.id }) {
            return PairAnalysis(a: first, b: second)
        }
        return suggestedPair(for: first, in: sites)
    }

    private func suggestedPair(for first: LotSite, in sites: [LotSite]) -> PairAnalysis? {
        sites.lazy.filter { $0.id != first.id }.map { PairAnalysis(a: first, b: $0) }
            .min { ComparisonOrder.overlap.precedes($0, $1) }
    }

    mutating func select(_ pair: PairAnalysis) {
        firstID = pair.a.id
        secondID = pair.b.id
    }

    mutating func swap(_ pair: PairAnalysis) {
        firstID = pair.b.id
        secondID = pair.a.id
    }
}

enum ComparisonOrder: String, CaseIterable {
    case overlap = "Longest overlap", opened = "Closest opening", closed = "Closest closing"
    case duration = "Similar lifespan", images = "Shared image years", events = "Shared event years", name = "Name"

    private func sortValue(_ pair: PairAnalysis) -> Int {
        switch self {
        case .overlap: pair.gap() - pair.sharedYears()
        case .opened: abs(pair.a.opened - pair.b.opened)
        case .closed: abs(pair.a.closed - pair.b.closed)
        case .duration: abs(pair.a.span() - pair.b.span())
        case .images: -Set(pair.a.withDrawings().map(\.year)).intersection(pair.b.withDrawings().map(\.year)).count
        case .events: -pair.sharedEvents().count
        case .name: 0
        }
    }

    func precedes(_ lhs: PairAnalysis, _ rhs: PairAnalysis) -> Bool {
        let left = sortValue(lhs), right = sortValue(rhs)
        if left != right { return left < right }
        let order = lhs.b.name.localizedStandardCompare(rhs.b.name)
        return order == .orderedSame ? lhs.b.id < rhs.b.id : order == .orderedAscending
    }

    func detail(_ pair: PairAnalysis) -> String {
        let value = abs(sortValue(pair))
        switch self {
        case .overlap:
            if pair.gap() > 0 { return "\(pair.years(value)) apart" }
            return "\(pair.years(value)) in common"
        case .opened, .closed: return value == 0 ? "Same year" : "\(pair.years(value)) apart"
        case .duration: return value == 0 ? "Same length" : "\(pair.years(value)) difference"
        case .images, .events: return "\(pair.years(value)) in both records"
        case .name: return "\(pair.b.typeName()) · \(pair.b.status.description())"
        }
    }
}

enum ComparisonRestriction: String, CaseIterable {
    case type = "Same type", status = "Same status", state = "Same region", saved = "Saved", personal = "My sites"

    func allows(_ pair: PairAnalysis, saved: Set<String>) -> Bool {
        switch self {
        case .type: pair.a.typeName() == pair.b.typeName()
        case .status: pair.a.status == pair.b.status
        case .state: !pair.a.state.trimmed().isEmpty && pair.a.state.localizedCaseInsensitiveCompare(pair.b.state) == .orderedSame
        case .saved: saved.contains(pair.b.id)
        case .personal: pair.b.owned()
        }
    }
}

struct ComparisonQuery {
    var text = ""
    var order: ComparisonOrder = .overlap
    var restrictions = Set<ComparisonRestriction>()
    var collection: UUID?

    func results(relativeTo anchor: LotSite, in sites: [LotSite], saved: Set<String>, folders: [LotFolder]) -> [PairAnalysis] {
        let words = text.searchWords()
        let members = collection.map { id in Set(folders.first { $0.id == id }?.ids ?? []) }
        return sites.compactMap { candidate -> PairAnalysis? in
            guard candidate.id != anchor.id, members?.contains(candidate.id) != false, candidate.matches(words) else { return nil }
            let pair = PairAnalysis(a: anchor, b: candidate)
            return restrictions.allSatisfy { $0.allows(pair, saved: saved) } ? pair : nil
        }.sorted { order.precedes($0, $1) }
    }

    mutating func toggle(_ option: ComparisonRestriction) {
        if !restrictions.insert(option).inserted { restrictions.remove(option) }
    }

    mutating func clear() {
        restrictions = []
        text = ""
        collection = nil
    }
}

struct ComparisonChooser: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    let pair: PairAnalysis
    let side: ComparisonSide
    let select: (LotSite) -> Void
    @State private var query = ComparisonQuery()

    var body: some View {
        let anchor = pair.counterpart(of: pair.site(on: side))
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Datum.gutter) {
                    reference(anchor)
                    LotSearch(query: $query.text, hint: "Site, city or year")
                    restrictions()
                    sorting()
                    candidates(query.results(relativeTo: anchor, in: archive.sites, saved: book.savedIDs, folders: book.folders))
                }.insets().padding(.vertical, Gap.s14)
            }.lotSurface().navigationTitle("Choose site \(side.rawValue)")
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
                .scrollDismissesKeyboard(.immediately)
        }.tint(Ink.orange)
    }

    private func reference(_ site: LotSite) -> some View {
        HStack {
            pair.side(of: site).marker()
            Text("Compare with \(site.name)").font(ArchiveType.headline)
        }
    }

    private func restrictions() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.s7) {
                ForEach(ComparisonRestriction.allCases, id: \.self) { option in
                    Button { query.toggle(option) } label: {
                        LotChip(title: option.rawValue, selected: query.restrictions.contains(option))
                    }.buttonStyle(LotPress())
                }
            }
        }.scrollIndicators(.hidden)
    }

    private func sorting() -> some View {
        ViewThatFits(in: .horizontal) {
            HStack { orderMenu(); Spacer(); collectionMenu() }
            VStack(alignment: .leading) { orderMenu(); collectionMenu() }
        }.font(ArchiveType.control)
    }

    private func orderMenu() -> some View {
        Menu {
            Picker("Sort", selection: $query.order) {
                ForEach(ComparisonOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: {
            Label(query.order.rawValue, systemImage: "arrow.up.arrow.down").fixedSize().frame(minHeight: Datum.minimumTarget)
        }
    }

    @ViewBuilder private func collectionMenu() -> some View {
        if !book.folders.isEmpty {
            Menu {
                Picker("Collection", selection: $query.collection) {
                    Text("All sites").tag(nil as UUID?)
                    ForEach(book.folders) { Text($0.name).tag(Optional($0.id)) }
                }
            } label: {
                Label(query.collection.flatMap(book.folder)?.name ?? "All sites", systemImage: "folder")
                    .frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    @ViewBuilder private func candidates(_ items: [PairAnalysis]) -> some View {
        if items.isEmpty {
            LotHint(icon: "magnifyingglass", headline: "No matches", detail: "Try a different search or remove a filter.")
            Button("Clear filters") { query.clear() }.buttonStyle(LotPrimaryStyle())
        }
        ForEach(items, id: \.b.id) { item in
            Button { select(item.b); dismiss() } label: { optionRow(item) }.buttonStyle(LotPress())
        }
    }

    private func optionRow(_ item: PairAnalysis) -> some View {
        HStack(spacing: Datum.gutter) {
            LotImage(file: item.b.cover()?.file ?? "", pixels: 240)
                .frame(width: 72, height: 80).clipShape(.rect(cornerRadius: Corner.r11))
            VStack(alignment: .leading, spacing: Gap.s6) {
                Text(item.b.name).font(ArchiveType.headline)
                Text("\(item.b.place()) · \(item.b.lifespan())").font(ArchiveType.detail).foregroundStyle(Ink.muted)
                Text(query.order.detail(item)).font(ArchiveType.detailStrong).foregroundStyle(side.color())
            }.multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if item.b.id == pair.site(on: side).id { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.orange) }
        }.padding(Gap.s10).plate()
    }
}
