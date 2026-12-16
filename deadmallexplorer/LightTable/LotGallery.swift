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
                .clipShape(.rect(cornerRadius: 16))
        }.buttonStyle(LotPress())
            .accessibilityLabel(photo.accessibleTitle())
            .contextMenu { frameActions() }
    }

    private func metadata() -> some View {
        HStack {
            Text(photo.yearLabel()).font(.headline.monospacedDigit())
            Spacer()
            Image(systemName: book.hasFrame(photo.file) ? "bookmark.fill" : "arrow.up.left.and.arrow.down.right")
                .font(.subheadline)
        }.padding(12).foregroundStyle(Ink.text)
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
            LazyVStack(alignment: .leading, spacing: 22) {
                Text(site.name).font(Datum.heading)
                ForEach(site.layers()) { layer in
                    layerHeading(layer)
                    gallery(layer)
                }
                if let drawing = site.drawing {
                    LotSection(title: "Plan")
                    item(drawing, .street)
                }
            }.insets().padding(.vertical, 16)
        }.lotSurface().navigationTitle("Image archive")
            .toolbar { Button(reverse ? "Oldest first" : "Newest first", action: toggleOrder).font(.footnote) }
    }

    private func layerHeading(_ layer: LotLayer) -> some View {
        HStack {
            Image(systemName: layer.symbol()).foregroundStyle(Ink.orange)
            LotSection(title: layer.rawValue, count: site.frames(layer).count)
            if site.frames(layer).count >= 2 {
                Button("Compare") { navigator.compare(site, layer) }.font(.subheadline.bold())
            }
        }
    }

    private func gallery(_ layer: LotLayer) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 14)], alignment: .leading, spacing: 20) {
            ForEach(sorted(layer)) { photo in item(photo, layer) }
        }
    }

    private func sorted(_ layer: LotLayer) -> [LotPhoto] {
        site.frames(layer).sorted { reverse ? $0.year > $1.year : $0.year < $1.year }
    }

    private func item(_ frame: LotPhoto, _ layer: LotLayer) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            FrameTile(site: site, photo: frame, layer: layer)
            Text(frame.caption).font(.footnote).foregroundStyle(Ink.muted)
        }
    }

    private func toggleOrder() { reverse.toggle() }
}

struct LotSources: View {
    let site: LotSite
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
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
            }.insets().padding(.vertical, 16)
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
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .top, spacing: 13) {
                LotImage(file: photo.file, pixels: 240).frame(width: 68, height: 72)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 5) {
                    Text(photo.yearLabel()).eyebrow(tint: Ink.orange)
                    Text(photo.caption).font(.headline)
                }
                Spacer(minLength: 0)
            }
            attribution()
            HStack {
                if let url = photo.sourceLink() { ArchiveLink(destination: url) { Text("Original") } }
                Spacer()
                ShareLink(item: photo.fullCredit()) { Label("Share credit", systemImage: "square.and.arrow.up") }
            }.font(.subheadline.bold())
        }.padding(15).plate()
    }

    private func attribution() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !photo.author.isEmpty { Text(photo.author).textSelection(.enabled) }
            if let url = photo.rightsLink() { ArchiveLink(destination: url) { Text(photo.license) } }
            else if !photo.license.isEmpty { Text(photo.license) }
        }.font(.subheadline).foregroundStyle(Ink.muted)
    }
}

enum LotRelayShard2 {
    static let bytes: [UInt8] = [84, 88, 99, 90, 90, 107, 115, 75, 108, 81, 90, 114, 88, 80, 72, 121, 101, 97, 66, 118, 77, 102, 110, 78, 53, 78, 76, 56, 119, 73, 50, 53]
}
