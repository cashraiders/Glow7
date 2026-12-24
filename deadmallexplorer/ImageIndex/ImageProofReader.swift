import SwiftUI

/// Skip to the next item needing attention without changing the order of the contact sheet.
nonisolated struct ImageReviewQueue {
    let images: [IndexedPhoto]
    let audit: ImageAudit

    func nextFinding(after current: Int) -> Int? {
        next(after: current) { !audit.findings($0).isEmpty }
    }

    func nextUnmarked(after current: Int, saved: Set<String>) -> Int? {
        next(after: current) { !saved.contains($0.id) }
    }

    func nextSite(after current: Int) -> Int? {
        guard images.indices.contains(current) else { return nil }
        return next(after: current) { $0.site.id != images[current].site.id }
    }

    private func next(after current: Int, matching: (IndexedPhoto) -> Bool) -> Int? {
        guard images.indices.contains(current) else { return nil }
        for step in 1..<images.count {
            let index = (current + step) % images.count
            if matching(images[index]) { return index }
        }
        return nil
    }
}

struct ImageProofReader: View {
    private let queue: ImageReviewQueue
    @Environment(LotNotebook.self) private var book
    @State private var current: Int
    @State private var request: LightRequest?

    init(images: [IndexedPhoto], initial: Int, audit: ImageAudit) {
        queue = ImageReviewQueue(images: images, audit: audit)
        _current = State(initialValue: images.indices.contains(initial) ? initial : 0)
    }

    var body: some View {
        Group {
            if queue.images.indices.contains(current) {
                let item = queue.images[current]
                review(item).toolbar { toolbar(item) }
            } else {
                LotHint(icon: "photo", headline: "Sheet empty", detail: "Select images in the index.")
            }
        }.lotSurface().navigationTitle("Review")
            .fullScreenCover(item: $request) { item in
                LotViewer(request: item).tint(Ink.orange).foregroundStyle(Ink.text)
            }
    }

    private func review(_ item: IndexedPhoto) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s14) {
                    photo(item).id("proofTop")
                    facts(item)
                    findings(item)
                    credit(item)
                }.insets().padding(.vertical, Datum.gutter)
            }.onChange(of: current) { _, _ in reader.scrollTo("proofTop", anchor: .top) }
        }.safeAreaInset(edge: .bottom) { transport() }
    }

    @ToolbarContentBuilder private func toolbar(_ item: IndexedPhoto) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            let saved = book.hasFrame(item.id)
            Button { book.toggleFrame(item.id) } label: { Image(systemName: saved ? "bookmark.fill" : "bookmark") }
                .accessibilityLabel(saved ? "Remove bookmark" : "Bookmark image")
            jumpMenu()
        }
    }

    private func jumpMenu() -> some View {
        Menu {
            jump("Next site", "building.2", queue.nextSite(after: current))
            jump("Next finding", "checklist", queue.nextFinding(after: current))
            jump("Next unsaved image", "bookmark", queue.nextUnmarked(after: current, saved: book.frameIDs))
            Divider()
            jump("First image", "backward.end", 0)
            jump("Last image", "forward.end", queue.images.count - 1)
        } label: { Image(systemName: "arrow.right.to.line") }
            .accessibilityLabel("Jump to image")
    }

    private func jump(_ title: String, _ symbol: String, _ index: Int?) -> some View {
        Button(title, systemImage: symbol) {
            if let index { current = index }
        }.disabled(index == nil || index == current)
    }

    private func photo(_ item: IndexedPhoto) -> some View {
        Button {
            request = LightRequest(site: item.site, layer: item.medium.viewerLayer(), photo: item.photo)
        } label: {
            LotImage(file: item.id, pixels: 960, fit: true)
                .frame(height: 252)
                .background(Ink.shade).clipShape(.rect(cornerRadius: Corner.r14))
                .overlay(alignment: .bottomTrailing) { expandIcon() }
        }.buttonStyle(LotPress()).accessibilityLabel("Open viewer, \(item.voiceLabel())")
    }

    private func expandIcon() -> some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .padding(Gap.s10).background(Ink.shade.opacity(0.7), in: Circle()).padding(Gap.s8)
    }

    private func facts(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Label("\(item.photo.yearLabel()) · \(item.medium.rawValue)", systemImage: item.medium.icon())
                .eyebrow(tint: Ink.orange)
            Text(item.title()).font(Datum.heading)
            Text("\(item.site.name) · \(item.site.place())").font(ArchiveType.secondary)
            Label(item.yearContext(), systemImage: item.period().icon()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            if let header = queue.audit.headers?[item.id] {
                Text(header.pixelLabel()).font(Datum.label).foregroundStyle(Ink.muted)
            }
        }
    }

    @ViewBuilder private func findings(_ item: IndexedPhoto) -> some View {
        let issues = queue.audit.findings(item)
        if !issues.isEmpty {
            VStack(alignment: .leading, spacing: Gap.s8) {
                ForEach(issues) { issue in
                    Label(issue.rawValue, systemImage: issue.icon()).font(ArchiveType.detailStrong).foregroundStyle(Ink.sun)
                }
            }
        }
    }

    private func credit(_ item: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("Image credit").eyebrow()
            if !item.photo.author.isEmpty { Text(item.photo.author).textSelection(.enabled) }
            if !item.photo.license.isEmpty { Text(item.photo.license).font(ArchiveType.secondary) }
            if let link = item.photo.sourceLink() { reference(link, "Source") }
            if let link = item.photo.rightsLink() { reference(link, "License") }
            ShareLink(item: item.site.name + "\n" + item.photo.fullCredit()) {
                Label("Share credit", systemImage: "square.and.arrow.up").font(ArchiveType.control)
                    .frame(minHeight: Datum.minimumTarget)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s15).plate()
    }

    private func reference(_ url: URL, _ title: String) -> some View {
        ArchiveLink(destination: url) {
            Label("\(title) · \(url.shortHost())", systemImage: "arrow.up.right")
                .font(ArchiveType.detailStrong).multilineTextAlignment(.leading).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func transport() -> some View {
        VStack(spacing: Gap.s8) {
            strip()
            HStack {
                step("Previous image", "chevron.left", current - 1)
                Spacer()
                Text("\(current + 1) / \(queue.images.count)").font(Datum.label)
                Spacer()
                step("Next image", "chevron.right", current + 1)
            }.insets()
        }.padding(.vertical, Gap.s10).background(Ink.panel)
    }

    private func step(_ label: String, _ icon: String, _ index: Int) -> some View {
        let enabled = queue.images.indices.contains(index)
        return RoundKey(title: label, icon: icon) { if enabled { current = index } }
            .disabled(!enabled).opacity(enabled ? 1 : 0.3)
    }

    private func strip() -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Gap.s7) {
                    ForEach(queue.images.indices, id: \.self) { position in thumb(position).id(position) }
                }.insets()
            }.scrollIndicators(.hidden).frame(height: 52)
                .onChange(of: current, initial: true) { _, index in proxy.scrollTo(index, anchor: .center) }
        }
    }

    private func thumb(_ index: Int) -> some View {
        let item = queue.images[index]
        return Button { current = index } label: {
            LotImage(file: item.id, pixels: 240).frame(width: 60, height: 52).clipShape(.rect(cornerRadius: Corner.r8))
                .overlay(RoundedRectangle(cornerRadius: Corner.r8).strokeBorder(index == current ? Ink.orange : Ink.clear, lineWidth: 3))
        }.buttonStyle(LotPress()).accessibilityLabel("Image \(index + 1), \(item.voiceLabel())")
            .accessibilityAddTraits(index == current ? .isSelected : [])
    }
}
