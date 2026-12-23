import SwiftUI

struct FrameTile: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    let site: LotSite
    let photo: LotPhoto
    let layer: LotLayer

    var body: some View {
        Button(action: view) {
            LotImage(file: photo.file, pixels: 640).frame(height: 140)
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { metadata() }
                .clipShape(.rect(cornerRadius: Corner.r16))
        }.buttonStyle(LotPress())
            .accessibilityLabel(photo.accessibleTitle())
            .contextMenu { frameActions() }
    }

    private func metadata() -> some View {
        HStack {
            Text(photo.yearLabel()).font(ArchiveType.numericHeading)
            Spacer()
            Image(systemName: book.hasFrame(photo.file) ? "bookmark.fill" : "arrow.up.left.and.arrow.down.right")
                .font(ArchiveType.secondary)
        }.padding(Datum.gutter).foregroundStyle(Ink.text)
    }

    @ViewBuilder private func frameActions() -> some View {
        Button(book.hasFrame(photo.file) ? "Remove from library" : "Save image to library",
               systemImage: "bookmark", action: bookmark)
        Button("Write note", systemImage: "square.and.pencil", action: annotate)
        ShareLink(item: photo.fullCredit()) { Label("Share credit", systemImage: "square.and.arrow.up") }
    }

    private func view() { navigator.view(site, layer, photo) }
    private func bookmark() { book.toggleFrame(photo.file) }
    private func annotate() { navigator.annotate(site, frame: photo.file) }
}

struct LotGallery: View {
    @Environment(LotCoordinator.self) private var navigator
    let site: LotSite
    @State private var reverse = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s22) {
                Text(site.name).font(Datum.heading)
                ForEach(site.layers()) { layer in
                    layerHeading(layer)
                    gallery(layer)
                }
                if let drawing = site.drawing {
                    LotSection(title: "Plan")
                    item(drawing, .street)
                }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Image archive")
            .toolbar { Button(reverse ? "Oldest first" : "Newest first", action: toggleOrder).font(ArchiveType.detail) }
    }

    private func layerHeading(_ layer: LotLayer) -> some View {
        HStack {
            Image(systemName: layer.symbol()).foregroundStyle(Ink.orange)
            LotSection(title: layer.rawValue, count: site.frames(layer).count)
            if site.frames(layer).count >= 2 {
                Button("Compare") { navigator.compare(site, layer) }.font(ArchiveType.emphasis)
            }
        }
    }

    private func gallery(_ layer: LotLayer) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: Gap.s14)], alignment: .leading, spacing: Datum.inset) {
            ForEach(sorted(layer)) { photo in item(photo, layer) }
        }
    }

    private func sorted(_ layer: LotLayer) -> [LotPhoto] {
        site.frames(layer).sorted { reverse ? $0.year > $1.year : $0.year < $1.year }
    }

    private func item(_ frame: LotPhoto, _ layer: LotLayer) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            FrameTile(site: site, photo: frame, layer: layer)
            Text(frame.caption).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func toggleOrder() { reverse.toggle() }
}

struct LotSources: View {
    let site: LotSite
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s16) {
                Text(site.name).font(Datum.heading)
                historyReferences()
                ForEach(site.layers()) { layer in
                    Text(layer.rawValue).eyebrow()
                    ForEach(site.frames(layer)) { photo in CreditPlate(photo: photo) }
                }
                if let plan = site.drawing {
                    Text("Floor plan").eyebrow()
                    CreditPlate(photo: plan)
                }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Sources & credits")
    }

    @ViewBuilder private func historyReferences() -> some View {
        if !site.sources.isEmpty {
            Text("Site history").eyebrow()
            ForEach(site.sourceLinks(), id: \.self) { link in
                ArchiveLink(destination: link) {
                    GuideLine(icon: "link", title: link.shortHost(), detail: linkTitle(link), symbol: "arrow.up.right")
                }.plate()
            }
        }
    }

    private func linkTitle(_ link: URL) -> String {
        link.lastPathComponent.removingPercentEncoding?.replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ").capitalized ?? link.path
    }
}

struct CreditPlate: View {
    let photo: LotPhoto
    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s13) {
            HStack(alignment: .top, spacing: Gap.s13) {
                LotImage(file: photo.file, pixels: 240).frame(width: 68, height: 72)
                    .clipShape(.rect(cornerRadius: Corner.r10))
                VStack(alignment: .leading, spacing: Gap.s5) {
                    Text(photo.yearLabel()).eyebrow(tint: Ink.orange)
                    Text(photo.caption).font(ArchiveType.headline)
                }
                Spacer(minLength: 0)
            }
            attribution()
            HStack {
                if let url = photo.sourceLink() { ArchiveLink(destination: url) { Text("Original") } }
                Spacer()
                ShareLink(item: photo.fullCredit()) { Label("Share credit", systemImage: "square.and.arrow.up") }
            }.font(ArchiveType.emphasis)
        }.padding(Gap.s15).plate()
    }

    private func attribution() -> some View {
        VStack(alignment: .leading, spacing: Gap.s6) {
            if !photo.author.isEmpty { Text(photo.author).textSelection(.enabled) }
            if let url = photo.rightsLink() { ArchiveLink(destination: url) { Text(photo.license) } }
            else if !photo.license.isEmpty { Text(photo.license) }
        }.font(ArchiveType.secondary).foregroundStyle(Ink.muted)
    }
}
