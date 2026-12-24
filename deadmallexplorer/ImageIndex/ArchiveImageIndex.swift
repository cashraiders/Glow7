import SwiftUI

struct ArchiveImageIndex: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @State private var model = ImageIndexModel()
    @State private var headers: [String: ImageHeader]?

    var body: some View {
        let images = IndexedPhoto.catalog(archive.sites)
        let files = images.map(\.id)
        let catalog = ImageCatalog(images: images, marks: libraryMarks(), headers: headers)
        ImageIndexBrowser(model: model, catalog: catalog)
            .task(id: files) { await inspect(files) }
    }

    private func libraryMarks() -> ImageLibraryMarks {
        ImageLibraryMarks(saved: book.frameIDs, savedSites: book.savedIDs, annotated: Set(book.notes.compactMap(\.photo)))
    }

    private func inspect(_ files: [String]) async {
        model.selection.prune(keeping: Set(files))
        if let headers, Set(files) == Set(headers.keys) { return }
        let reader = ImageHeaderReader()
        guard let values = try? await reader.load(files), !Task.isCancelled else { return }
        headers = values
    }
}

struct ImageInspection: Hashable {
    let file: String
}

private struct ImageIndexBrowser: View {
    @Bindable var model: ImageIndexModel
    let catalog: ImageCatalog
    @State private var confirmClear = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let matches = model.results(catalog)
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s14) {
                searchBar()
                if model.filter.count() > 0 { activeFilters() }
                displayControls(matches)
                results(matches)
            }.insets().padding(.vertical, Datum.gutter)
        }.lotSurface().navigationTitle("Image index")
            .scrollDismissesKeyboard(.immediately)
            .toolbar { commands() }
            .safeAreaInset(edge: .bottom) { selectionBar(matches) }
            .sheet(item: $model.panel) { panel in
                NavigationStack { sheet(panel) }.tint(Ink.orange).presentationBackground(Ink.night)
            }
            .confirmationDialog("Clear this contact sheet?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear selection", role: .destructive, action: model.clearSelection)
            } message: { Text("Your images and bookmarks stay in the archive.") }
            .navigationDestination(for: ImageInspection.self) { target in
                ImageInspector(initial: target.file, catalog: catalog, model: model)
            }
    }

    @ToolbarContentBuilder private func commands() -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(model.selecting ? "Done" : "Select") { model.selecting.toggle() }
                .accessibilityIdentifier("imageIndex.selection")
            Button { model.panel = .help } label: { Image(systemName: "questionmark.circle") }
                .accessibilityLabel("How to use the image index")
        }
    }

    @ViewBuilder private func sheet(_ panel: ImagePanel) -> some View {
        switch panel {
        case .refine: ImageFilterEditor(catalog: catalog, initial: model.filter, apply: model.apply)
        case .sheet: ImageContactSheet(model: model, catalog: catalog)
        case .help: ImageIndexGuide()
        }
    }

    private func searchBar() -> some View {
        HStack(spacing: Gap.s8) {
            LotSearch(query: $model.filter.search, hint: model.filter.field.hint())
            RoundKey(title: "Filter images", icon: "slider.horizontal.3", active: model.filter.count() > 0) {
                model.panel = .refine
            }
        }
    }

    private func activeFilters() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.s8) {
                if model.filter.scope != .all {
                    removable(model.filter.scope.rawValue) { model.filter.scope = .all }
                }
                if let years = model.filter.dateLabel() {
                    removable(years) { model.filter.clearYears() }
                }
                if let issue = model.filter.finding {
                    removable(issue.rawValue) { model.filter.finding = nil }
                }
                ForEach(model.filter.active()) { facet in
                    removable("\(facet.rawValue) · \(model.filter.summary(facet))") { model.filter.clear(facet) }
                }
                Button("Reset filters") { model.filter.resetFilters() }.font(ArchiveType.control)
            }
        }.scrollIndicators(.hidden)
    }

    private func removable(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            HStack(spacing: Gap.s8) {
                Text(title).lineLimit(1).truncationMode(.middle).frame(maxWidth: 198)
                Image(systemName: "xmark")
            }.font(ArchiveType.detailBold).frame(minHeight: Datum.minimumTarget).padding(.horizontal, Gap.s13)
                .foregroundStyle(Ink.orange).plate(radius: Corner.r14)
        }.accessibilityLabel("Remove \(title)")
    }

    private func displayControls(_ images: [IndexedPhoto]) -> some View {
        VStack(spacing: Gap.s10) {
            HStack {
                fieldMenu()
                Spacer()
                orderMenu()
            }.font(ArchiveType.control)
            Picker("Layout", selection: $model.layout) {
                ForEach(ImageLayout.allCases) { layout in
                    Image(systemName: layout.icon()).accessibilityLabel(layout.rawValue).tag(layout)
                }
            }.pickerStyle(.segmented)
            resultSummary(images)
        }
    }

    private func fieldMenu() -> some View {
        Menu {
            Picker("Search field", selection: $model.filter.field) {
                ForEach(ImageSearchField.allCases) { field in Text(field.rawValue).tag(field) }
            }
        } label: {
            Label(model.filter.field.rawValue, systemImage: "magnifyingglass").frame(minHeight: Datum.minimumTarget)
        }.accessibilityLabel("Search in \(model.filter.field.rawValue)")
    }

    private func orderMenu() -> some View {
        Menu {
            Picker("Order images", selection: $model.order) {
                ForEach(ImageOrder.allCases) { order in
                    Text(order.rawValue).tag(order).disabled(order == .size && catalog.audit.headers == nil)
                }
            }
        } label: {
            Label(model.order.rawValue, systemImage: "arrow.up.arrow.down").frame(minHeight: Datum.minimumTarget)
        }.accessibilityLabel("Sort images, \(model.order.rawValue)")
    }

    private func resultSummary(_ images: [IndexedPhoto]) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(images.count) of \(catalog.images.count) images").font(ArchiveType.control)
                .accessibilityIdentifier("imageIndex.results")
            Spacer()
            if let text = ImageOverview(images).rangeLabel() { Text(text).font(Datum.label).foregroundStyle(Ink.muted) }
        }
    }

    @ViewBuilder private func results(_ images: [IndexedPhoto]) -> some View {
        if catalog.images.isEmpty {
            LotHint(icon: "photo", headline: "No images in the archive", detail: "Add photos to a personal site to start an index.")
        } else if images.isEmpty {
            noMatches()
        } else {
            switch model.layout {
            case .grid: grid(images)
            case .list: list(images)
            case .grouped: ImageGroupBrowser(images: images, catalog: catalog, model: model)
            case .checks: ImageCheckBrowser(images: images, catalog: catalog, model: model)
            }
        }
    }

    private func noMatches() -> some View {
        VStack {
            LotHint(icon: "photo.on.rectangle", headline: "No matching images", detail: "Try a different search field or clear your filters.")
            Button("Show all images", action: model.resetSearch).buttonStyle(.bordered)
        }
    }

    private func grid(_ images: [IndexedPhoto]) -> some View {
        let minimum: CGFloat = typeSize.isAccessibilitySize ? 260 : 142
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: Datum.gutter)], spacing: Gap.s14) {
            ForEach(images) { item in ImageIndexCell(item: item, model: model, audit: catalog.audit, compact: true) }
        }
    }

    private func list(_ images: [IndexedPhoto]) -> some View {
        LazyVStack(spacing: Datum.gutter) {
            ForEach(images) { item in ImageIndexCell(item: item, model: model, audit: catalog.audit, compact: false) }
        }
    }

    @ViewBuilder private func selectionBar(_ images: [IndexedPhoto]) -> some View {
        let count = model.selection.order.count
        if model.selecting || count > 0 {
            HStack(spacing: Datum.gutter) {
                if model.selecting { selectionMenu(images) }
                Button(action: model.showSheet) {
                    Label("Contact sheet (\(count))", systemImage: "square.grid.3x3")
                        .font(ArchiveType.control).frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                        .foregroundStyle(Ink.night).background(Ink.orange, in: .rect(cornerRadius: Corner.r12))
                }.buttonStyle(LotPress()).disabled(count == 0).opacity(count == 0 ? 0.6 : 1)
                    .accessibilityIdentifier("imageIndex.contact")
                if count > 0 {
                    RoundKey(title: "Clear selection", icon: "xmark") { confirmClear = true }
                }
            }.insets().padding(.vertical, Gap.s8).background(Ink.panel)
        }
    }

    private func selectionMenu(_ matches: [IndexedPhoto]) -> some View {
        let count = model.selection.selectedCount(in: matches)
        return Menu {
            Button("Select all results") { model.selection.include(matches) }.disabled(count == matches.count)
            Button("Deselect results") { model.selection.exclude(matches) }.disabled(count == 0)
            Button("Invert results") { model.selection.invert(matches) }.disabled(matches.isEmpty)
        } label: {
            Image(systemName: "checklist").frame(width: Datum.minimumTarget, height: Datum.minimumTarget)
        }.accessibilityLabel("Select from results").accessibilityValue("\(count) of \(matches.count)")
    }
}

private struct ImageIndexCell: View {
    let item: IndexedPhoto
    let model: ImageIndexModel
    let audit: ImageAudit
    let compact: Bool
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book

    var body: some View {
        let position = model.selection.position(item)
        control(position)
            .buttonStyle(LotPress())
            .accessibilityLabel(item.voiceLabel())
            .accessibilityValue(status(position))
            .accessibilityAddTraits(position != nil ? .isSelected : [])
            .contextMenu { menu(position != nil) }
    }

    @ViewBuilder private func control(_ position: Int?) -> some View {
        if model.selecting {
            Button { model.select(item) } label: { card(position) }
        } else {
            NavigationLink(value: ImageInspection(file: item.id)) { card(position) }
        }
    }

    private func card(_ position: Int?) -> some View {
        Group {
            if compact { thumbnail(position) }
            else { captioned(position) }
        }.multilineTextAlignment(.leading).plate(radius: Corner.r14)
            .overlay(RoundedRectangle(cornerRadius: Corner.r14).strokeBorder(position == nil ? Ink.clear : Ink.orange, lineWidth: 2))
    }

    private func thumbnail(_ position: Int?) -> some View {
        VStack(alignment: .leading, spacing: Gap.s7) {
            LotImage(file: item.id, pixels: 420).aspectRatio(1.3, contentMode: .fit)
                .overlay(Datum.veil)
                .overlay(alignment: .topTrailing) { corner(position) }
                .overlay(alignment: .bottomLeading) { year().padding(Gap.s10) }
                .clipShape(.rect(cornerRadius: Corner.r14))
            Text(item.site.name).font(ArchiveType.detailBold).lineLimit(2, reservesSpace: true)
                .padding(.horizontal, Gap.s10).padding(.bottom, Gap.s10)
        }
    }

    private func captioned(_ position: Int?) -> some View {
        HStack(alignment: .top, spacing: Datum.gutter) {
            LotImage(file: item.id, pixels: 420).frame(width: 92, height: 110)
                .overlay(alignment: .topTrailing) { corner(position) }.clipShape(.rect(cornerRadius: Corner.r10))
            VStack(alignment: .leading, spacing: Gap.s6) {
                year().foregroundStyle(Ink.orange)
                Text(item.site.name).font(ArchiveType.control)
                Text(item.title()).font(ArchiveType.secondary).lineLimit(3)
                Text(item.photo.author).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                if let issue = audit.findings(item).first {
                    Label(issue.rawValue, systemImage: issue.icon()).font(ArchiveType.caption).foregroundStyle(Ink.sun)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(Gap.s10)
    }

    private func year() -> some View {
        Label(item.photo.yearLabel(), systemImage: item.medium.icon()).font(Datum.label)
    }

    @ViewBuilder private func corner(_ position: Int?) -> some View {
        if position != nil || model.selecting || book.hasFrame(item.id) {
            Group {
                if let position { Text(String(position)).font(Datum.label) }
                else { Image(systemName: model.selecting ? "circle" : "bookmark.fill").font(ArchiveType.detail) }
            }.frame(minWidth: 30, minHeight: 30).padding(.horizontal, Gap.s3)
                .foregroundStyle(position == nil ? Ink.text : Ink.night)
                .background(position == nil ? Ink.shade.opacity(0.8) : Ink.orange, in: Capsule())
                .padding(Gap.s6)
        }
    }

    private func status(_ position: Int?) -> String {
        var labels = [String]()
        if let position { labels.append("Selected, number \(position)") }
        if book.hasFrame(item.id) { labels.append("Saved") }
        return labels.joined(separator: ", ")
    }

    @ViewBuilder private func menu(_ selected: Bool) -> some View {
        Button(selected ? "Remove from sheet" : "Add to sheet", systemImage: selected ? "minus.circle" : "plus.circle") {
            model.selection.toggle(item)
        }
        Button("Open viewer", systemImage: "arrow.up.left.and.arrow.down.right") {
            navigator.view(item.site, item.medium.viewerLayer(), item.photo)
        }
        Button(book.hasFrame(item.id) ? "Remove bookmark" : "Bookmark image", systemImage: "bookmark") {
            book.toggleFrame(item.id)
        }
        Button("Write note", systemImage: "square.and.pencil") { navigator.annotate(item.site, frame: item.id) }
        Button("Open site", systemImage: item.site.siteIcon()) { navigator.open(item.site) }
    }
}
