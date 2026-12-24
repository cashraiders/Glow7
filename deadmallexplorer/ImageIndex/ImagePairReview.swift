import SwiftUI

struct ImagePair {
    let images: [IndexedPhoto]
    private(set) var first: Int
    private(set) var second: Int

    init?(_ images: [IndexedPhoto]) {
        guard images.count >= 2 else { return nil }
        self.images = images
        first = 0
        second = 1
    }

    mutating func chooseFirst(_ index: Int) {
        guard images.indices.contains(index) else { return }
        if second == index { second = first }
        first = index
    }

    mutating func chooseSecond(_ index: Int) {
        guard images.indices.contains(index) else { return }
        if first == index { first = second }
        second = index
    }

    mutating func swapSides() {
        (first, second) = (second, first)
    }

    func nextAvailable() -> Int? {
        guard images.count > 2 else { return nil }
        let next = (second + 1) % images.count
        return first == next ? (next + 1) % images.count : next
    }

    func elapsed() -> String {
        let span = abs(images[first].photo.year - images[second].photo.year)
        if span == 0 { return "Same year" }
        return span == 1 ? "1 year apart" : "\(span) years apart"
    }

    func caveat() -> String {
        let left = images[first], right = images[second]
        if left.site.id != right.site.id { return "Different sites. Compare subjects and context, not physical changes." }
        if left.medium != right.medium { return "Different image types. Coverage and scale may differ." }
        return "Images may have different viewpoints and scales."
    }

    func matchSummary() -> [String] {
        let left = images[first], right = images[second]
        var result: [String] = []
        if left.site.id == right.site.id { result.append("Same site") }
        if left.medium == right.medium { result.append("Same image type") }
        if left.period() == right.period() { result.append("Same phase") }
        if left.photo.author == right.photo.author && !left.photo.author.trimmed().isEmpty { result.append("Same author") }
        if let source = left.photo.sourceLink(), source == right.photo.sourceLink() { result.append("Same source") }
        return result
    }

    func choiceLabel(_ index: Int) -> String {
        let item = images[index]
        return "\(index + 1) · \(item.photo.yearLabel()) · \(item.site.name) · \(item.medium.rawValue)"
    }
}

private enum ImagePairLayout: String, CaseIterable {
    case full = "Full views", overlay = "Overlay"
}

struct ImagePairReview: View {
    @State private var pair: ImagePair?
    @State private var layout = ImagePairLayout.full
    @State private var mode = RevealMode.divider
    @State private var horizontal = 0.5
    @State private var vertical = 0.5
    let audit: ImageAudit

    init(images: [IndexedPhoto], audit: ImageAudit) {
        _pair = State(initialValue: ImagePair(images))
        self.audit = audit
    }

    var body: some View {
        ScrollView {
            if let pair {
                review(pair)
            } else {
                LotHint(icon: "photo.stack", headline: "Choose two images", detail: "Add another image to the contact sheet.")
            }
        }.lotSurface().navigationTitle("Compare images")
    }

    private func review(_ pair: ImagePair) -> some View {
        let first = pair.images[pair.first], second = pair.images[pair.second]
        return VStack(alignment: .leading, spacing: Gap.s14) {
            pairPicker(pair)
            StudyModes(options: ImagePairLayout.allCases, selection: $layout) { $0.rawValue }
            if layout == .full { originals(first, second) }
            else { overlay(first, second) }
            summary(pair)
            comparisonTable(first, second)
            credits(first, second)
        }.insets().padding(.vertical, Datum.gutter)
    }

    private func pairPicker(_ pair: ImagePair) -> some View {
        VStack(spacing: Gap.s8) {
            choice("A", pair, pair.first, choose: selectFirst)
            choice("B", pair, pair.second, choose: selectSecond)
            HStack {
                Button("Swap", systemImage: "arrow.left.arrow.right", action: swap)
                Spacer()
                if let next = pair.nextAvailable() {
                    Button("Change B", systemImage: "forward.end") { selectSecond(next) }
                }
            }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }
    }

    private func choice(_ label: String, _ pair: ImagePair, _ index: Int, choose: @escaping (Int) -> Void) -> some View {
        Menu {
            ForEach(pair.images.indices, id: \.self) { position in
                Button { choose(position) } label: {
                    if index == position { Label(pair.choiceLabel(position), systemImage: "checkmark") }
                    else { Text(pair.choiceLabel(position)) }
                }
            }
        } label: {
            HStack(spacing: Gap.s10) {
                Text(label).compactBadge(tint: label == "A" ? Ink.orange : Ink.blue)
                Text(pair.choiceLabel(index)).font(ArchiveType.detailStrong).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(ArchiveType.detail)
            }.padding(Gap.s10).plate()
        }.accessibilityLabel("Image \(label), \(pair.choiceLabel(index))")
    }

    private func selectFirst(_ index: Int) {
        pair?.chooseFirst(index)
        center()
    }

    private func selectSecond(_ index: Int) {
        pair?.chooseSecond(index)
        center()
    }

    private func swap() {
        pair?.swapSides()
        center()
    }

    private func center() {
        horizontal = 0.5
        vertical = 0.5
    }

    private func originals(_ first: IndexedPhoto, _ second: IndexedPhoto) -> some View {
        VStack(spacing: Gap.s10) {
            original("A", first, tint: Ink.orange)
            original("B", second, tint: Ink.blue)
        }
    }

    private func original(_ key: String, _ item: IndexedPhoto, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            LotImage(file: item.id, pixels: 960, fit: true).frame(height: 200)
                .background(Ink.shade).clipShape(.rect(cornerRadius: Corner.r12))
            HStack(alignment: .firstTextBaseline) {
                Text(key).compactBadge(tint: tint)
                Text(item.title()).font(ArchiveType.detail)
            }
        }.accessibilityElement(children: .combine)
    }

    private func overlay(_ first: IndexedPhoto, _ second: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            ComparisonPane(first: first.photo, last: second.photo, split: $horizontal, lensY: $vertical, mode: mode)
                .frame(height: 292).clipShape(.rect(cornerRadius: Corner.r14))
            StudyModes(options: RevealMode.allCases, selection: $mode) { $0.rawValue }
            Text("B is the background. \(mode.hint) The overlay crops both images to fit.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            overlayControls()
        }
    }

    private func overlayControls() -> some View {
        VStack {
            HStack {
                Slider(value: $horizontal, in: 0...1)
                    .accessibilityLabel(mode == .blend ? "Opacity of A" : "Horizontal position")
                RoundKey(title: "Center overlay", icon: "scope", action: center)
            }
            if mode == .lens {
                Slider(value: $vertical, in: 0...1).accessibilityLabel("Vertical position")
            }
        }
    }

    private func summary(_ pair: ImagePair) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text(pair.elapsed()).font(Datum.heading)
            Text(pair.caveat()).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
            let shared = pair.matchSummary()
            if !shared.isEmpty {
                Text(shared.joined(separator: " · ")).font(ArchiveType.detailBold).foregroundStyle(Ink.mint)
            }
        }
    }

    private func comparisonTable(_ first: IndexedPhoto, _ second: IndexedPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s13) {
            Text("A and B").eyebrow()
            row("Place", first.site.place(), second.site.place())
            row("Site history", first.yearContext(), second.yearContext())
            row("Author", first.photo.author, second.photo.author)
            row("License", first.photo.license, second.photo.license)
            row("Dimensions", audit.headers?[first.id]?.pixelLabel(), audit.headers?[second.id]?.pixelLabel())
        }.padding(Gap.s14).plate()
    }

    private func row(_ title: String, _ first: String?, _ second: String?) -> some View {
        VStack(alignment: .leading, spacing: Gap.s4) {
            Text(title).font(ArchiveType.detail).foregroundStyle(Ink.muted)
            comparisonValue("A", first, tint: Ink.orange)
            comparisonValue("B", second, tint: Ink.blue)
        }
    }

    private func comparisonValue(_ key: String, _ value: String?, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key).font(Datum.label).foregroundStyle(tint)
            Text(value.flatMap { $0.trimmed().isEmpty ? nil : $0 } ?? "Unlisted").font(ArchiveType.secondary)
            Spacer()
        }.accessibilityElement(children: .combine)
    }

    private func credits(_ first: IndexedPhoto, _ second: IndexedPhoto) -> some View {
        NavigationLink {
            ImageCreditExport(images: [first, second], audit: audit)
        } label: {
            GuideLine(icon: "doc.text", title: "Export this pair", detail: "Citations in A, B order")
        }.buttonStyle(LotPress()).plate()
    }
}
