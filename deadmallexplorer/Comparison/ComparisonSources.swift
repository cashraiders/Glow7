import SwiftUI

struct ComparisonCitation: Identifiable {
    let site: LotSite
    let photo: LotPhoto?
    let url: URL?
    var id: String { "\(site.id)/" + (photo?.file ?? url?.absoluteString ?? "") }

    static func references(_ site: LotSite) -> [Self] {
        var seen = Set<URL>()
        return site.sourceLinks().compactMap { url in
            guard seen.insert(url).inserted else { return nil }
            return Self(site: site, photo: nil, url: url)
        }
    }

    static func credits(_ site: LotSite) -> [Self] {
        site.withDrawings().map { Self(site: site, photo: $0, url: $0.sourceLink()) }
    }

    func title() -> String {
        if let photo { return "\(photo.year) · \(photo.caption)" }
        guard let url else { return site.name }
        let path = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        return path.isEmpty || path == "/" ? url.shortHost() : path.replacingOccurrences(of: "_", with: " ")
    }

    func format() -> String {
        guard let photo else { return "Site history" }
        return site.comparisonFormat(photo)
    }

    func contributor() -> String? {
        guard let photo, photo.author != "Personal archive" else { return nil }
        return photo.author
    }

    func contains(_ words: [String]) -> Bool {
        let terms = [site.name, title(), photo?.author, photo?.license, url?.absoluteString]
        return terms.compactMap { $0 }.joined(separator: " ").containsWords(words)
    }

    func referenceText() -> String {
        [site.name, format(), photo?.fullCredit() ?? url?.absoluteString].compactMap { $0 }.joined(separator: "\n")
    }
}

enum CitationGrouping: String, CaseIterable {
    case host = "Websites", url = "Exact links", author = "Creators", license = "Licenses"

    func key(for entry: ComparisonCitation) -> String? {
        let value: String?
        switch self {
        case .host: value = entry.url?.shortHost().lowercased()
        case .url: value = entry.url?.absoluteString
        case .author: value = entry.contributor()
        case .license: value = entry.photo?.license
        }
        guard let value = value?.trimmed(), !value.isEmpty else { return nil }
        return value
    }

    func canonical(_ title: String) -> String {
        if self == .url { return title }
        return title.searchWords().joined(separator: " ").lowercased()
    }

    func explanation() -> String {
        switch self {
        case .host: "Shared websites can point to different pages. The comparison ignores the www prefix."
        case .url: "Only identical web addresses count as a match. Page fragments are kept."
        case .author: "Matches use the credited name. Two creators can share a name. Unnamed personal images are excluded."
        case .license: "The same license label may have different terms. Open each image’s rights link to check."
        }
    }

    func imageOnly() -> Bool { self == .author || self == .license }
}

enum CitationScope: String, CaseIterable {
    case all = "All records", history = "History only", images = "Images only"

    func entries(in site: LotSite) -> [ComparisonCitation] {
        switch self {
        case .all: ComparisonCitation.references(site) + ComparisonCitation.credits(site)
        case .history: ComparisonCitation.references(site)
        case .images: ComparisonCitation.credits(site)
        }
    }
}

enum CitationOverlap: String, CaseIterable {
    case all = "All", shared = "In both", first = "Only A", second = "Only B"

    func accepts(_ section: CitationSection, pair: PairAnalysis) -> Bool {
        switch self {
        case .all: true
        case .shared: section.shared()
        case .first: !section.shared() && section.count(for: pair.a) > 0
        case .second: !section.shared() && section.count(for: pair.b) > 0
        }
    }
}

struct CitationSection: Identifiable {
    let id: String
    let title: String
    let entries: [ComparisonCitation]

    func count(for site: LotSite) -> Int { entries.filter { $0.site.id == site.id }.count }

    func shared() -> Bool { Set(entries.map(\.site.id)).count == 2 }

    func matches(_ words: [String]) -> Bool {
        title.containsWords(words) || entries.contains { $0.contains(words) }
    }

    func report() -> String {
        ([title] + entries.map { $0.referenceText() }).joined(separator: "\n\n")
    }
}

struct CitationIndex {
    let sections: [CitationSection]
    let missing: [ComparisonCitation]

    init(pair: PairAnalysis, grouping: CitationGrouping, scope: CitationScope) {
        let active = grouping.imageOnly() ? CitationScope.images : scope
        let entries = [pair.a, pair.b].flatMap(active.entries)
        let buckets = Dictionary(grouping: entries) { grouping.key(for: $0).map(grouping.canonical) }
        missing = buckets[nil] ?? []
        sections = buckets.compactMap { key, bucket in
            guard let key, let first = bucket.first, let title = grouping.key(for: first) else { return nil }
            return CitationSection(id: key, title: title, entries: bucket)
        }.sorted { Self.compare($0, $1) }
    }

    private static func compare(_ a: CitationSection, _ b: CitationSection) -> Bool {
        if a.shared() != b.shared() { return a.shared() }
        if a.entries.count != b.entries.count { return a.entries.count > b.entries.count }
        return a.title.localizedStandardCompare(b.title) == .orderedAscending
    }

    func common() -> [CitationSection] { sections.filter { $0.shared() } }

    func count(for site: LotSite) -> Int { sections.filter { $0.count(for: site) > 0 }.count }

    func filtered(pair: PairAnalysis, search: String, overlap: CitationOverlap) -> [CitationSection] {
        let words = search.searchWords()
        return sections.filter { overlap.accepts($0, pair: pair) && $0.matches(words) }
    }

    func summary(_ pair: PairAnalysis) -> String {
        "A · \(count(for: pair.a))     B · \(count(for: pair.b))     In both · \(common().count)"
    }

    func displayList(_ pair: PairAnalysis, grouping: CitationGrouping, sections: [CitationSection]) -> String {
        let heading = [pair.name(), grouping.rawValue, grouping.explanation()]
        return (heading + sections.map { $0.report() }).joined(separator: "\n\n")
    }
}

struct ComparisonSources: View {
    @Environment(LotCoordinator.self) private var navigator
    let pair: PairAnalysis
    @State private var grouping = CitationGrouping.host
    @State private var scope = CitationScope.all
    @State private var overlap = CitationOverlap.all
    @State private var search = ""
    @State private var expanded = Set<String>()

    var body: some View {
        let index = CitationIndex(pair: pair, grouping: grouping, scope: scope)
        let sections = index.filtered(pair: pair, search: search, overlap: overlap)
        LazyVStack(alignment: .leading, spacing: Gap.s14) {
            controls()
            summary(index)
            overlapBar()
            LotSearch(query: $search, hint: "Source, creator or site")
            heading(index, sections)
            if sections.isEmpty { empty() }
            ForEach(sections) { group in section(group) }
            if !index.missing.isEmpty { missing(index.missing) }
            originalRecords()
        }.onChange(of: grouping) { _, _ in expanded.removeAll() }
    }

    private func controls() -> some View {
        HStack {
            groupingMenu()
            Spacer()
            if !grouping.imageOnly() { scopeMenu() }
        }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
    }

    private func groupingMenu() -> some View {
        Menu {
            Picker("Group by", selection: $grouping) {
                ForEach(CitationGrouping.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: { Label(grouping.rawValue, systemImage: "square.stack.3d.up") }
    }

    private func scopeMenu() -> some View {
        Menu {
            Picker("Include", selection: $scope) {
                ForEach(CitationScope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        } label: { Label(scope.rawValue, systemImage: "slider.horizontal.3") }
    }

    private func summary(_ index: CitationIndex) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("All \(grouping.rawValue.lowercased())").eyebrow()
            Text(index.summary(pair)).font(ArchiveType.numericHeading).foregroundStyle(Ink.mint)
            Text(grouping.explanation()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s15).plate()
    }

    private func overlapBar() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.s8) {
                ForEach(CitationOverlap.allCases, id: \.self) { item in
                    Button { overlap = item } label: {
                        LotChip(title: item.rawValue, selected: overlap == item)
                    }.buttonStyle(LotPress())
                }
            }
        }.scrollIndicators(.hidden)
    }

    private func heading(_ index: CitationIndex, _ sections: [CitationSection]) -> some View {
        HStack {
            LotSection(title: "Groups", count: sections.count)
            if !sections.isEmpty {
                ShareLink(item: index.displayList(pair, grouping: grouping, sections: sections))
                    .accessibilityLabel("Share listed groups")
                expandControl(sections)
            }
        }
    }

    private func expandControl(_ sections: [CitationSection]) -> some View {
        let visible = Set(sections.map(\.id))
        let allOpen = visible.isSubset(of: expanded)
        return RoundKey(title: allOpen ? "Collapse groups" : "Expand groups",
                        icon: allOpen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") {
            if allOpen { expanded.subtract(visible) } else { expanded.formUnion(visible) }
        }
    }

    @ViewBuilder private func empty() -> some View {
        LotHint(icon: "books.vertical", headline: "No groups found", detail: "Try a different grouping or include more sources.")
        Button("Show all websites", action: clear).buttonStyle(LotPrimaryStyle())
    }

    private func clear() {
        search = ""
        overlap = .all
        scope = .all
        grouping = .host
    }

    private func isOpen(_ group: CitationSection) -> Binding<Bool> {
        Binding(get: { expanded.contains(group.id) }, set: { showing in
            if showing { expanded.insert(group.id) } else { expanded.remove(group.id) }
        })
    }

    private func section(_ group: CitationSection) -> some View {
        DisclosureGroup(isExpanded: isOpen(group)) {
            ForEach(group.entries) { entry in
                Divider().padding(.vertical, Gap.s6)
                citation(entry)
            }
        } label: { groupTitle(group) }
            .padding(Gap.s14).plate()
    }

    private func groupTitle(_ group: CitationSection) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text(group.title).font(ArchiveType.headline).lineLimit(4).multilineTextAlignment(.leading)
            HStack {
                ForEach(ComparisonSide.allCases) { side in
                    let count = group.count(for: pair.site(on: side))
                    if count > 0 {
                        Text("\(side.rawValue) · \(count)").compactBadge(tint: side.color())
                    }
                }
            }
        }
    }

    private func citation(_ entry: ComparisonCitation) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            HStack {
                pair.side(of: entry.site).marker()
                Text(entry.site.name).font(ArchiveType.control)
                Spacer()
                ShareLink(item: entry.referenceText()).accessibilityLabel("Share reference")
            }
            if let photo = entry.photo { imageLink(photo, site: entry.site) }
            else { Text(entry.title()).font(ArchiveType.secondary).textSelection(.enabled) }
            if let link = entry.url { webLink(link) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func imageLink(_ photo: LotPhoto, site: LotSite) -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            Button { navigator.view(site, site.comparisonLayer(of: photo), photo) } label: {
                HStack {
                    LotImage(file: photo.file, pixels: 240).frame(width: 65, height: 56).clipShape(.rect(cornerRadius: Corner.r7))
                    Text(photo.accessibleTitle()).font(ArchiveType.secondary).multilineTextAlignment(.leading)
                }
            }.buttonStyle(LotPress())
            Text(photo.author).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            if let url = photo.rightsLink() {
                ArchiveLink(destination: url) { Label(photo.license, systemImage: "arrow.up.right") }
                    .font(ArchiveType.detailStrong)
            } else if !photo.license.isEmpty {
                Text(photo.license).font(ArchiveType.detailStrong)
            }
        }
    }

    private func webLink(_ url: URL) -> some View {
        ArchiveLink(destination: url) {
            Label(url.absoluteString, systemImage: "arrow.up.right")
                .font(ArchiveType.detail).multilineTextAlignment(.leading)
                .frame(minHeight: Datum.minimumTarget)
        }
    }

    private func missing(_ entries: [ComparisonCitation]) -> some View {
        DisclosureGroup("Ungrouped records · \(entries.count)") {
            Text("All records without a value for this grouping, before search and overlap filters.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            ForEach(entries) { entry in citation(entry).padding(.top, Gap.s10) }
        }.padding(Gap.s14).plate()
    }

    private func originalRecords() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Original source lists").eyebrow()
            ForEach([pair.a, pair.b]) { site in
                if !site.withDrawings().isEmpty || !site.sourceLinks().isEmpty {
                    Button { navigator.openIndex(site) } label: {
                        GuideLine(icon: "books.vertical", title: pair.title(for: site))
                    }.buttonStyle(LotPress()).plate()
                }
            }
        }
    }
}
