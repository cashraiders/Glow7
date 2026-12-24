import SwiftUI

struct ImageContactSheet: View {
    let model: ImageIndexModel
    let catalog: ImageCatalog
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @State private var arranging = false
    @State private var showCaptions = true
    @State private var saveFailed = false

    var body: some View {
        let images = model.selection.entries(in: catalog)
        Group {
            if images.isEmpty { empty() }
            else if arranging { editor(images) }
            else { sheet(images) }
        }.lotSurface().navigationTitle("Contact sheet")
            .toolbar { controls(images) }
            .safeAreaInset(edge: .bottom) {
                if !images.isEmpty && !arranging { bottomBar(images) }
            }
            .alert("Could not save bookmarks", isPresented: $saveFailed) {
                Button("OK") {}
            } message: { Text("Your selection is still open. Check device storage and try again.") }
    }

    @ToolbarContentBuilder private func controls(_ images: [IndexedPhoto]) -> some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(arranging ? "Done" : "Close") {
                if arranging { arranging = false } else { dismiss() }
            }
        }
        if !images.isEmpty {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button(arranging ? "View sheet" : "Reorder images", systemImage: arranging ? "square.grid.3x3" : "list.bullet") {
                        arranging.toggle()
                    }
                    sortMenu()
                    Button("Reverse order", systemImage: "arrow.up.arrow.down") {
                        model.selection.reverse()
                    }.disabled(images.count < 2)
                    if !arranging {
                        Toggle("Show captions", isOn: $showCaptions)
                        Button("Add images", systemImage: "plus", action: model.showResults)
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                    .accessibilityLabel("Contact sheet options")
            }
        }
    }

    private func sortMenu() -> some View {
        Menu("Sort sheet", systemImage: "arrow.up.arrow.down") {
            ForEach(ImageOrder.allCases) { sort in
                Button(sort.rawValue) { model.selection.arrange(sort, in: catalog) }
                    .disabled(sort == .size && catalog.audit.headers == nil)
            }
        }
    }

    private func empty() -> some View {
        VStack {
            LotHint(icon: "square.grid.3x3", headline: "No images selected",
                    detail: "Choose images for comparison or to export their credits.")
            Button("Choose images", action: model.showResults).buttonStyle(LotPrimaryStyle())
        }.insets()
    }

    private func editor(_ images: [IndexedPhoto]) -> some View {
        List {
            Section {
                ForEach(images) { item in
                    orderRow(item).listRowBackground(Ink.panel)
                }.onMove(perform: reorder).onDelete { remove($0, from: images) }
            } header: {
                Text("Drag to rearrange").eyebrow()
            } footer: {
                Text("Removing an entry from this sheet keeps the original image and any bookmarks.")
            }
        }.environment(\.editMode, .constant(.active)).scrollContentBackground(.hidden)
    }

    private func orderRow(_ item: IndexedPhoto) -> some View {
        HStack(spacing: Gap.s10) {
            LotImage(file: item.id, pixels: 240).frame(width: 56, height: 58).clipShape(.rect(cornerRadius: Corner.r7))
            VStack(alignment: .leading, spacing: Gap.s4) {
                Text(item.site.name).font(ArchiveType.control)
                Text("\(item.photo.yearLabel()) · \(item.medium.rawValue)").font(Datum.label).foregroundStyle(Ink.muted)
                Text(item.title()).font(ArchiveType.caption).lineLimit(2)
            }
        }.accessibilityElement(children: .combine)
    }

    private func reorder(_ offsets: IndexSet, _ destination: Int) {
        model.selection.move(from: offsets, to: destination)
    }

    private func remove(_ indices: IndexSet, from images: [IndexedPhoto]) {
        model.selection.exclude(indices.compactMap { images.indices.contains($0) ? images[$0] : nil })
        if model.selection.order.isEmpty { arranging = false }
    }

    private func sheet(_ images: [IndexedPhoto]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s16) {
                summary(images)
                workflows(images)
                bookmarkButton(images)
                heading(images.count)
                thumbnails(images)
            }.insets().padding(.vertical, Datum.gutter)
        }
    }

    private func summary(_ images: [IndexedPhoto]) -> some View {
        let overview = ImageOverview(images)
        return VStack(alignment: .leading, spacing: Gap.s10) {
            HStack {
                Text(overview.rangeLabel() ?? "").font(ArchiveType.period).foregroundStyle(Ink.orange)
                Spacer()
                if let storage = catalog.audit.sizeLabel(images) {
                    Text(storage).font(Datum.label).foregroundStyle(Ink.muted)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack { numbers(overview) }
                VStack(alignment: .leading) { numbers(overview) }
            }
        }.padding(Gap.s15).plate()
    }

    @ViewBuilder private func numbers(_ overview: ImageOverview) -> some View {
        number("Sites", overview.siteCount())
        number("Years", overview.years.count)
        number("Authors", overview.authorCount())
    }

    private func number(_ label: String, _ amount: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.s3) {
            Text(String(amount)).font(ArchiveType.numericStat)
            Text(label).font(ArchiveType.detailStrong).foregroundStyle(Ink.muted).fixedSize()
        }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private func workflows(_ images: [IndexedPhoto]) -> some View {
        VStack(spacing: 0) {
            NavigationLink {
                ImageProofReader(images: images, initial: 0, audit: catalog.audit)
            } label: {
                GuideLine(icon: "rectangle.stack", title: "Review images", detail: "Step through the sheet at full width")
            }
            if images.count > 1 {
                Divider()
                NavigationLink {
                    ImagePairReview(images: images, audit: catalog.audit)
                } label: {
                    GuideLine(icon: "rectangle.split.2x1", title: "Compare two images", detail: "Choose any two views on this sheet")
                }
            }
        }.buttonStyle(LotPress()).plate()
    }

    private func bookmarkButton(_ images: [IndexedPhoto]) -> some View {
        let fresh = images.filter { !book.hasFrame($0.id) }
        let title = fresh.isEmpty ? "All images bookmarked" : "Bookmark \(fresh.count) more"
        return Button {
            saveFailed = !book.saveFrames(fresh.map(\.id))
        } label: {
            Label(title, systemImage: fresh.isEmpty ? "bookmark.fill" : "bookmark")
                .font(ArchiveType.control).frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                .foregroundStyle(fresh.isEmpty ? Ink.mint : Ink.orange)
        }.buttonStyle(LotPress()).disabled(fresh.isEmpty).plate()
    }

    private func heading(_ count: Int) -> some View {
        HStack {
            LotSection(title: "Images", count: count)
            Button("Reorder") { arranging = true }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func thumbnails(_ images: [IndexedPhoto]) -> some View {
        let size: CGFloat = showCaptions ? 138 : 90
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: size), spacing: Gap.s9)], spacing: Gap.s10) {
            ForEach(Array(images.enumerated()), id: \.element.id) { index, item in
                NavigationLink {
                    ImageProofReader(images: images, initial: index, audit: catalog.audit)
                } label: {
                    thumbnail(item, index + 1)
                }.buttonStyle(LotPress()).accessibilityLabel("Image \(index + 1), \(item.voiceLabel())")
                    .contextMenu { cellActions(item, index) }
            }
        }
    }

    private func thumbnail(_ item: IndexedPhoto, _ number: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.s7) {
            LotImage(file: item.id, pixels: 420, fit: true).aspectRatio(1, contentMode: .fit)
                .background(Ink.shade).overlay(alignment: .topLeading) {
                    Text(String(number)).font(Datum.label).padding(Gap.s6).background(Ink.shade.opacity(0.82), in: Capsule())
                        .padding(Gap.s5)
                }.clipShape(.rect(cornerRadius: Corner.r10))
            if showCaptions {
                Text(item.photo.yearLabel()).font(Datum.label).foregroundStyle(Ink.orange)
                Text(item.title()).font(ArchiveType.detail).multilineTextAlignment(.leading).lineLimit(2, reservesSpace: true)
            }
        }
    }

    @ViewBuilder private func cellActions(_ item: IndexedPhoto, _ index: Int) -> some View {
        if index > 0 {
            Button("Move to start", systemImage: "arrow.up.to.line") { reorder(IndexSet(integer: index), 0) }
        }
        if index < model.selection.order.count - 1 {
            Button("Move to end", systemImage: "arrow.down.to.line") {
                reorder(IndexSet(integer: index), model.selection.order.count)
            }
        }
        Button("Remove from sheet", systemImage: "minus.circle") { model.selection.toggle(item) }
    }

    private func bottomBar(_ images: [IndexedPhoto]) -> some View {
        HStack(spacing: Gap.s10) {
            RoundKey(title: "Add images", icon: "plus", action: model.showResults)
            NavigationLink {
                ImageCreditExport(images: images, audit: catalog.audit)
            } label: {
                Label("Export credits", systemImage: "doc.badge.arrow.up")
            }.buttonStyle(LotPrimaryStyle())
        }.insets().padding(.vertical, Gap.s10).background(Ink.panel)
    }
}
