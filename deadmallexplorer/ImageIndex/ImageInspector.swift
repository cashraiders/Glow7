import SwiftUI

struct ImageInspector: View {
    let initial: String
    let catalog: ImageCatalog
    let model: ImageIndexModel
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @Environment(\.dismiss) private var dismiss
    @State private var displayed: String?

    var body: some View {
        let file = displayed ?? initial
        Group {
            if let item = catalog.lookup(file), archive.site(item.site.id)?.withDrawings().contains(where: { $0.file == file }) == true {
                page(item).id(file).toolbar { tools(item) }
            } else {
                LotHint(icon: "photo", headline: "Image removed", detail: "Return to the index to choose another image.")
            }
        }.lotSurface().navigationTitle("Image record")
    }

    private func page(_ item: IndexedPhoto) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s18) {
                resultSteps(item)
                preview(item)
                caption(item)
                selectionButton(item)
                attribution(item)
                fileDetails(item)
                findings(item)
                timeline(item)
                consecutive(item)
                relatedGroups(item)
                annotations(item)
                siteButton(item)
            }.insets().padding(.vertical, Datum.gutter)
        }
    }

    @ToolbarContentBuilder private func tools(_ item: IndexedPhoto) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            let saved = book.hasFrame(item.id)
            Button { book.toggleFrame(item.id) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark") }
                .accessibilityLabel(saved ? "Remove bookmark" : "Bookmark image")
            Menu {
                Button("New note", systemImage: "square.and.pencil") { navigator.annotate(item.site, frame: item.id) }
                Button("Site gallery", systemImage: "photo.stack") { navigator.openGallery(item.site) }
                Button("Site sources", systemImage: "books.vertical") { navigator.openIndex(item.site) }
                ShareLink(item: item.site.name + "\n" + item.photo.fullCredit()) {
                    Label("Share credit", systemImage: "square.and.arrow.up")
                }
                if item.site.owned() {
                    Button("Edit site", systemImage: "pencil") { navigator.edit(item.site) }
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("Image actions")
        }
    }

    @ViewBuilder private func resultSteps(_ item: IndexedPhoto) -> some View {
        let results = model.results(catalog)
        if let position = results.firstIndex(where: { $0.id == item.id }), results.count > 1 {
            HStack {
                step("Previous result", "chevron.left", items: results, index: position - 1)
                Spacer()
                Text("Result \(position + 1) / \(results.count)").font(Datum.label).foregroundStyle(Ink.muted)
                Spacer()
                step("Next result", "chevron.right", items: results, index: position + 1)
            }
        }
    }

    private func step(_ label: String, _ symbol: String, items: [IndexedPhoto], index: Int) -> some View {
        let valid = items.indices.contains(index)
        return RoundKey(title: label, icon: symbol) {
            if valid { displayed = items[index].id }
        }.disabled(!valid).opacity(valid ? 1 : 0.3)
    }

    private func preview(_ item: IndexedPhoto) -> some View {
        Button { navigator.view(item.site, item.medium.viewerLayer(), item.photo) } label: {
            LotImage(file: item.id, pixels: 1280, fit: true).frame(height: 254)
                .background(Ink.shade).clipShape(.rect(cornerRadius: Corner.r14))
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").padding(Gap.s10)
                        .background(Ink.shade.opacity(0.65), in: Circle()).padding(Gap.s9)
                }
        }.buttonStyle(LotPress()).accessibilityLabel("Open viewer, \(item.voiceLabel())")
    }

    private func caption(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            HStack {
                Label(item.medium.rawValue, systemImage: item.medium.icon()).compactBadge()
                Text(item.photo.yearLabel()).font(ArchiveType.numericTitle)
            }
            Text(item.title()).font(Datum.heading).textSelection(.enabled)
            Text(item.site.name + " · " + item.site.place()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }
    }

    private func selectionButton(_ item: IndexedPhoto) -> some View {
        let position = model.selection.position(item)
        let label = position.map { "Remove image \($0) from sheet" } ?? "Add to contact sheet"
        return Button { model.selection.toggle(item) } label: {
            Label(label, systemImage: position == nil ? "plus.circle" : "checkmark.circle.fill")
                .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                .font(ArchiveType.control).foregroundStyle(position == nil ? Ink.orange : Ink.mint)
        }.buttonStyle(LotPress()).plate()
    }

    private func attribution(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Attribution").eyebrow()
            creditLine("Author", item.photo.author)
            creditLine("License", item.photo.license)
            if let link = item.photo.sourceLink() { external("Original source", link) }
            if let link = item.photo.rightsLink() { external("License details", link) }
        }.padding(Gap.s16).plate()
    }

    private func creditLine(_ label: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: Gap.s4) {
            Text(label).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            Text(text.trimmed().isEmpty ? "Unlisted" : text).font(ArchiveType.primaryMedium).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func external(_ label: String, _ url: URL) -> some View {
        ArchiveLink(destination: url) {
            HStack {
                VStack(alignment: .leading, spacing: Gap.s4) {
                    Text(label).font(ArchiveType.control).foregroundStyle(Ink.orange)
                    Text(url.shortHost()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(ArchiveType.detail)
            }.frame(minHeight: Datum.minimumTarget).contentShape(Rectangle())
        }
    }

    private func fileDetails(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text(item.origin()).eyebrow()
            Text(item.id).font(Datum.label).textSelection(.enabled)
            if let header = catalog.audit.headers?[item.id] {
                fileRow("Dimensions", header.pixelLabel())
                fileRow("Orientation", header.orientation())
                fileRow("Aspect ratio", header.aspectRatio())
                if let size = header.storageLabel() { fileRow("File size", size) }
            } else if catalog.audit.headers == nil { ProgressView("Reading dimensions…") }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s16).plate()
    }

    private func fileRow(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            Spacer()
            Text(value).font(Datum.label)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func findings(_ item: IndexedPhoto) -> some View {
        let issues = catalog.audit.findings(item)
        if !issues.isEmpty {
            DisclosureGroup {
                ForEach(issues) { issue in
                    GuideLine(icon: issue.icon(), title: issue.rawValue, detail: issue.explanation(), symbol: "", tint: Ink.sun)
                }
            } label: {
                Label("Checks to review (\(issues.count))", systemImage: "checklist").font(ArchiveType.control)
            }.padding(Gap.s15).plate()
        }
    }

    private func timeline(_ item: IndexedPhoto) -> some View {
        let events = item.sameYearEvents()
        return VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Place in history").eyebrow()
            Label(item.yearContext(), systemImage: item.period().icon()).font(ArchiveType.headline)
            if !events.isEmpty {
                eventList(item, events, "That year")
            } else if let nearest = item.nearestEvent() {
                eventList(item, [nearest], "Closest recorded event")
            }
        }.padding(Gap.s16).plate()
    }

    private func eventList(_ item: IndexedPhoto, _ events: [LotEvent], _ heading: String) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text(heading).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            ForEach(events.indices, id: \.self) { position in
                let event = events[position]
                Text(event.summary()).font(ArchiveType.control)
                Text(event.detail).font(ArchiveType.secondary)
                Button("Add event to timeline") { navigator.build(item.site, event: event) }
                    .font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func consecutive(_ item: IndexedPhoto) -> some View {
        let neighbors = item.adjacent(in: catalog.images)
        if neighbors.earlier != nil || neighbors.later != nil {
            Text("Same site and image type").eyebrow()
            if let earlier = neighbors.earlier { neighbor("Earlier", earlier) }
            if let later = neighbors.later { neighbor("Later", later) }
        }
    }

    private func neighbor(_ title: String, _ item: IndexedPhoto) -> some View {
        Button { displayed = item.id } label: {
            HStack(spacing: Datum.gutter) {
                LotImage(file: item.id, pixels: 240).frame(width: 76, height: 66).clipShape(.rect(cornerRadius: Corner.r10))
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(title + " · " + item.photo.yearLabel()).font(Datum.label).foregroundStyle(Ink.orange)
                    Text(item.title()).font(ArchiveType.secondary).lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right").font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }.multilineTextAlignment(.leading).padding(Gap.s10)
        }.buttonStyle(LotPress()).plate()
    }

    private func relatedGroups(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("Browse related images").eyebrow()
            ScrollView(.horizontal) {
                HStack(spacing: Gap.s8) {
                    ForEach([ImageFacet.creator, .year, .site, .medium, .license]) { facet in
                        relatedLink(facet, item)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func relatedLink(_ facet: ImageFacet, _ item: IndexedPhoto) -> some View {
        let value = facet.value(item, audit: catalog.audit)
        return Button {
            model.resetSearch()
            model.group = facet
            model.showGroup(value)
            dismiss()
        } label: {
            LotChip(title: "Same \(facet.rawValue.lowercased())", icon: facet.icon(), selected: false)
        }.buttonStyle(LotPress()).accessibilityHint("Replaces current filters and shows \(value.title)")
    }

    private func annotations(_ item: IndexedPhoto) -> some View {
        let notes = book.notes(for: item.site.id).filter { $0.photo == item.id }
        return VStack(spacing: Gap.s10) {
            HStack {
                LotSection(title: "Notes", count: notes.count)
                RoundKey(title: "Add note to image", icon: "square.and.pencil") {
                    navigator.annotate(item.site, frame: item.id)
                }
            }
            ForEach(notes) { note in MemoCard(note: note, site: item.site) }
        }
    }

    private func siteButton(_ item: IndexedPhoto) -> some View {
        Button { navigator.open(item.site) } label: {
            GuideLine(icon: item.site.siteIcon(), title: item.site.name, detail: "Open site history")
        }.buttonStyle(LotPress()).plate()
    }
}
