import SwiftUI

struct ImageFilterEditor: View {
    @Environment(\.dismiss) private var dismiss
    let catalog: ImageCatalog
    let apply: (ImageFilter) -> Void
    @State private var draft: ImageFilter

    init(catalog: ImageCatalog, initial: ImageFilter, apply: @escaping (ImageFilter) -> Void) {
        self.catalog = catalog
        self.apply = apply
        _draft = State(initialValue: initial)
    }

    var body: some View {
        let count = draft.matches(catalog).count
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                scopePicker()
                dates()
                section("Image", [.medium, .shape, .year, .decade, .period])
                section("Attribution", [.creator, .license, .host])
                section("Location", [.site, .city, .kind])
                checkPicker()
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Filter images")
            .toolbar { controls() }
            .safeAreaInset(edge: .bottom) { applyButton(count) }
    }

    @ToolbarContentBuilder private func controls() -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .primaryAction) {
            Button("Reset") { draft.resetFilters() }.disabled(draft.count() == 0)
        }
    }

    private func scopePicker() -> some View {
        Menu {
            Picker("Look in", selection: $draft.scope) {
                ForEach(ImageScope.allCases) { scope in Label(scope.rawValue, systemImage: scope.icon()).tag(scope) }
            }
        } label: {
            GuideLine(icon: draft.scope.icon(), title: "Look in", detail: draft.scope.rawValue, symbol: "chevron.up.chevron.down")
        }.buttonStyle(LotPress()).plate()
    }

    private func dates() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            HStack {
                Text("Date range").eyebrow()
                Spacer()
                if draft.dateLabel() != nil {
                    Button("Any year") { draft.clearYears() }.font(ArchiveType.control)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack { yearControls() }.fixedSize()
                VStack { yearControls() }
            }.frame(maxWidth: .infinity).padding(Gap.s8).plate()
        }
    }

    @ViewBuilder private func yearControls() -> some View {
        yearPicker("From", year: Binding(get: { draft.from }, set: { draft.setFrom($0) }))
        yearPicker("Through", year: Binding(get: { draft.through }, set: { draft.setThrough($0) }))
    }

    private func yearPicker(_ title: String, year: Binding<Int?>) -> some View {
        HStack {
            Text(title).font(ArchiveType.control)
            Picker(title, selection: year) {
                Text("Any").tag(Int?.none)
                ForEach(catalog.years(), id: \.self) { value in Text(String(value)).tag(Optional(value)) }
            }.labelsHidden().frame(minHeight: Datum.minimumTarget)
        }
    }

    private func section(_ title: String, _ facets: [ImageFacet]) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text(title).eyebrow()
            VStack(spacing: 0) {
                ForEach(facets.filter { $0.available(catalog.audit) }) { facet in
                    if facet != facets.first { Divider() }
                    facetLink(facet)
                }
            }.plate()
        }
    }

    private func facetLink(_ facet: ImageFacet) -> some View {
        NavigationLink {
            ImageFacetPicker(facet: facet, catalog: catalog, draft: $draft)
        } label: {
            HStack(spacing: Gap.s10) {
                Image(systemName: facet.icon()).foregroundStyle(Ink.orange).frame(width: 24)
                Text(facet.rawValue).font(ArchiveType.primaryMedium)
                Spacer()
                Text(draft.summary(facet)).foregroundStyle(draft.values(facet).isEmpty ? Ink.muted : Ink.mint)
                    .font(ArchiveType.secondary).lineLimit(2).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(ArchiveType.detailBold).foregroundStyle(Ink.muted)
            }.padding(Gap.s15).contentShape(Rectangle())
        }.buttonStyle(LotPress())
    }

    private func checkPicker() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Image checks").eyebrow()
            Menu {
                Picker("Finding", selection: $draft.finding) {
                    Text("Any").tag(ImageFinding?.none)
                    ForEach(ImageFinding.allCases) { issue in
                        Label(issue.rawValue, systemImage: issue.icon()).tag(Optional(issue))
                    }
                }
            } label: {
                GuideLine(icon: draft.finding?.icon() ?? "checklist", title: "Finding",
                          detail: draft.finding?.rawValue ?? "Any", symbol: "chevron.up.chevron.down")
            }.buttonStyle(LotPress()).plate()
            if let issue = draft.finding {
                Text(issue.explanation()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func applyButton(_ count: Int) -> some View {
        VStack(spacing: Gap.s8) {
            if !draft.search.trimmed().isEmpty {
                Text("Within search results for “\(draft.search)”").lineLimit(2).font(ArchiveType.detail)
            }
            Button(count == 1 ? "Show 1 image" : "Show \(count) images") { apply(draft) }
                .buttonStyle(LotPrimaryStyle()).disabled(count == 0)
        }.insets().padding(.vertical, Gap.s10).background(Ink.panel)
    }
}

private struct ImageFacetPicker: View {
    let facet: ImageFacet
    let catalog: ImageCatalog
    @Binding var draft: ImageFilter
    @State private var query = ""
    @State private var popular = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let options = catalog.options(facet, filter: draft)
        let visible = filtered(options)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s10) {
                explanation()
                if options.count > 6 { LotSearch(query: $query, hint: "Find a value") }
                optionsBar()
                if visible.isEmpty { empty() }
                ForEach(visible) { group in choice(group) }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle(facet.rawValue).scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) { done() }
    }

    private func filtered(_ options: [ImageGroup]) -> [ImageGroup] {
        let words = query.searchWords()
        let results = options.filter { $0.value.title.containsWords(words) }
        guard popular else { return results }
        return results.sorted {
            $0.images.count == $1.images.count ? $0.precedes($1) : $0.images.count > $1.images.count
        }
    }

    private func explanation() -> some View {
        Text("Choose one or more values. An image can match any value here and must match your other filters.")
            .font(ArchiveType.secondary).foregroundStyle(Ink.muted)
    }

    private func optionsBar() -> some View {
        HStack {
            Button(popular ? "Alphabetical" : "Most images") { popular.toggle() }
            Spacer()
            Button("Clear choices") { draft.clear(facet) }.disabled(draft.values(facet).isEmpty)
        }.frame(minHeight: Datum.minimumTarget).font(ArchiveType.control)
    }

    private func empty() -> some View {
        LotHint(icon: facet.icon(), headline: "No values found",
                detail: query.isEmpty ? "Clear another filter to see more choices." : "Try a shorter search.")
    }

    private func choice(_ group: ImageGroup) -> some View {
        let selected = draft.values(facet).contains(group.value)
        return Button { draft.toggle(group.value, for: facet) } label: {
            HStack(spacing: Gap.s10) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Ink.orange : Ink.muted).font(ArchiveType.panelTitle)
                choiceTitle(group)
                Spacer()
                Text(String(group.images.count)).font(Datum.label).foregroundStyle(Ink.muted)
            }.padding(Gap.s14).contentShape(Rectangle())
        }.plate().buttonStyle(LotPress()).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choiceTitle(_ group: ImageGroup) -> some View {
        VStack(alignment: .leading, spacing: Gap.s4) {
            Text(group.value.title).font(ArchiveType.primaryMedium)
            if let sample = group.images.first, facet == .site {
                Text("\(sample.site.place()) · \(sample.site.lifespan())").font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }.multilineTextAlignment(.leading)
    }

    private func done() -> some View {
        let count = draft.matches(catalog).count
        return Button("Done · \(count) \(count == 1 ? "match" : "matches")") { dismiss() }
            .buttonStyle(LotPrimaryStyle()).insets().padding(.vertical, Gap.s10).background(Ink.panel)
    }
}

private struct ImageGuideStep: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        GuideLine(icon: icon, title: title, detail: detail, symbol: "").plate()
    }
}

struct ImageIndexGuide: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s14) {
                searching()
                browsing()
                collecting()
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Image index guide")
            .toolbar { Button("Done") { dismiss() } }
    }

    @ViewBuilder private func searching() -> some View {
        Text("Search").eyebrow()
        ImageGuideStep(icon: "magnifyingglass", title: "Combine terms",
                       detail: "Try Detroit 2017, put “waiting room” in quotes to keep words together, or add -aerial to exclude a term.")
        ImageGuideStep(icon: "slider.horizontal.3", title: "Narrow your search",
                       detail: "Choose a search field below the search bar. Tap the sliders to combine dates, sites, authors and more.")
    }

    @ViewBuilder private func browsing() -> some View {
        Text("Browse").eyebrow()
        ImageGuideStep(icon: "chart.bar", title: "Browse groups",
                       detail: "Tap a group to focus on its images. Use the group menu to switch from authors to years, sources or places.")
        ImageGuideStep(icon: "checklist", title: "Review image checks",
                       detail: "Check for missing credits, small images and repeated references. The index reads local file headers and does not request external links.")
    }

    @ViewBuilder private func collecting() -> some View {
        Text("Collect").eyebrow()
        ImageGuideStep(icon: "square.grid.3x3", title: "Make a contact sheet",
                       detail: "Tap Select and choose images across several searches. Reorder the sheet and export a credit list. The selection lasts until you leave the index.")
        ImageGuideStep(icon: "bookmark", title: "Keep an image",
                       detail: "Press and hold a thumbnail to bookmark an image in Library, add a note or open the full viewer.")
    }
}
