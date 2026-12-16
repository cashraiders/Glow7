import SwiftUI

struct ChronicleMilestone: View {
    @Environment(LotArchive.self) private var archive
    @State private var enlargement: LotPhoto?
    @State private var showingReferences = false
    let item: ChronicleEntry
    let first: Bool
    let last: Bool
    let edit: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            yearHeader()
            eventCard()
        }
        .padding(.leading, 32).padding(.bottom, 14)
        .background(alignment: .leading) { rail() }
        .sheet(item: $enlargement) { ChronicleEnlargement(image: $0) }
    }

    private func tone() -> Color {
        item.proposal ? Ink.mint : Ink.orange
    }

    private func rail() -> some View {
        ZStack(alignment: .top) {
            if !last || !first {
                GeometryReader { proxy in
                    Rectangle().fill(Ink.rule)
                        .frame(width: 2, height: railLength(proxy.size.height))
                        .offset(x: 9, y: first ? 22 : 0)
                }
            }
            Image(systemName: item.proposal ? "diamond.fill" : "circle.fill")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(tone())
                .frame(width: 20, height: 20)
                .background(Ink.night, in: Circle())
                .overlay(Circle().strokeBorder(tone().opacity(0.5)))
                .padding(.top, 12)
        }
        .frame(width: 20, alignment: .top).accessibilityHidden(true)
    }

    private func railLength(_ height: CGFloat) -> CGFloat {
        if last { return 22 }
        return max(0, first ? height - 22 : height)
    }

    private func yearHeader() -> some View {
        HStack(spacing: 10) {
            Text(String(item.year)).font(.system(.title2, design: .monospaced, weight: .bold))
                .foregroundStyle(tone()).accessibilityAddTraits(.isHeader)
            Text(item.label()).compactBadge(tint: item.citation == nil ? Ink.mint : Ink.blue)
            Spacer(minLength: 0)
            eventMenu()
        }
    }

    private func eventMenu() -> some View {
        Menu {
            Button("Edit event", systemImage: "pencil", action: edit)
            Button("Remove event", systemImage: "trash", role: .destructive, action: delete)
        } label: {
            Image(systemName: "ellipsis").font(.headline.weight(.bold)).foregroundStyle(Ink.muted)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("Actions for \(item.title)")
    }

    private func eventCard() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo = item.photo { photograph(photo) }
            VStack(alignment: .leading, spacing: 8) {
                siteAttribution()
                Text(item.title).font(.title3.bold()).tracking(-0.2)
                if !item.note.isEmpty {
                    Text(item.note).font(.subheadline).foregroundStyle(Ink.text.opacity(0.89))
                        .lineSpacing(3).textSelection(.enabled)
                }
                if !item.references().isEmpty || item.hasEdits() { references() }
            }
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .plate().clipShape(.rect(cornerRadius: Datum.radius))
    }

    @ViewBuilder private func siteAttribution() -> some View {
        if let site = item.linkedSite(in: archive) {
            NavigationLink(value: LotRoute.record(site.id)) {
                HStack(spacing: 5) {
                    Text(site.name)
                    Image(systemName: "arrow.up.right").font(.caption2.weight(.bold))
                }
                .font(.footnote.weight(.semibold)).foregroundStyle(Ink.blue)
                .padding(.vertical, 4)
            }.accessibilityHint("Open site history")
        } else if let name = item.siteName {
            Text(name).font(.footnote.weight(.medium)).foregroundStyle(Ink.muted)
        }
    }

    @ViewBuilder private func photograph(_ photo: LotPhoto) -> some View {
        if item.availablePhoto(in: archive) != nil {
            Button { enlargement = photo } label: {
                LotImage(file: photo.file, pixels: 740)
                    .frame(height: 154)
                    .overlay(alignment: .bottom) { photoFooter(photo) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(LotPress()).accessibilityLabel("View image, \(photo.accessibleTitle())")
        } else {
            Label("Linked image was removed", systemImage: "photo")
                .font(.footnote).foregroundStyle(Ink.muted)
                .padding([.top, .horizontal], 15)
        }
    }

    private func photoFooter(_ photo: LotPhoto) -> some View {
        HStack {
            Text("Image · \(photo.yearLabel())")
                .font(Datum.label).padding(.horizontal, 9).padding(.vertical, 6)
                .background(Ink.shade.opacity(0.8), in: .rect(cornerRadius: 7))
            Spacer()
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.footnote.bold()).padding(8)
                .background(Ink.shade.opacity(0.8), in: Circle())
        }.foregroundStyle(Ink.text).padding(10)
    }

    private func references() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Divider().overlay(Ink.rule).padding(.top, 4)
            DisclosureGroup(isExpanded: $showingReferences) {
                VStack(alignment: .leading, spacing: 8) {
                    if let origin = item.citation, item.hasEdits() { original(origin) }
                    if let photo = item.photo {
                        Text(photo.chronicleDescription()).font(.footnote).foregroundStyle(Ink.muted)
                    }
                    let links = item.references()
                    ForEach(links.indices, id: \.self) { index in
                        if let url = links[index].webAddress() { source(url, index: index) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                Text(item.hasEdits() ? "Original & sources" : "Sources")
                    .font(.footnote.weight(.semibold)).foregroundStyle(Ink.muted)
                    .padding(.top, 6)
            }
        }
    }

    private func original(_ source: ChronicleCitation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(String(source.year)) · \(source.title)").font(.footnote.bold())
            Text(source.detail).font(.footnote).foregroundStyle(Ink.muted)
        }.padding(.top, 4)
    }

    private func sourceName(_ url: URL, index: Int) -> String {
        if url == item.photo?.rightsLink() { return "Usage rights" }
        if url == item.photo?.sourceLink() { return "Image · " + url.shortHost() }
        return "\(index + 1) · " + url.shortHost()
    }

    private func source(_ url: URL, index: Int) -> some View {
        ArchiveLink(destination: url) {
            Label(sourceName(url, index: index), systemImage: "arrow.up.right.square")
                .font(.footnote.weight(.semibold)).lineLimit(2)
                .padding(.vertical, 5)
        }
    }
}

private struct ChronicleEnlargement: View {
    @Environment(\.dismiss) private var dismiss
    let image: LotPhoto

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LotImage(file: image.file, pixels: 1800, fit: true)
                        .containerRelativeFrame(.vertical) { height, _ in max(240, height * 0.6) }
                        .background(Ink.shade).clipShape(.rect(cornerRadius: Datum.radius))
                    photoCaption()
                    links()
                }.insets().padding(.vertical, 18)
            }
            .lotSurface().navigationTitle("Linked image")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func photoCaption() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(image.yearLabel()).eyebrow(tint: Ink.orange)
            Text(image.caption).font(Datum.heading)
            if !image.chronicleCredit().isEmpty {
                Text(image.chronicleCredit()).font(.subheadline).foregroundStyle(Ink.muted)
            }
        }
    }

    @ViewBuilder private func links() -> some View {
        if let source = image.sourceLink() {
            ArchiveLink(destination: source) { GuideLine(icon: "link", title: "Image source", symbol: "arrow.up.right").plate() }
        }
        if let rights = image.rightsLink() {
            ArchiveLink(destination: rights) { GuideLine(icon: "doc.text", title: "Usage rights", symbol: "arrow.up.right").plate() }
        }
    }
}
