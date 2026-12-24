import SwiftUI

extension LotSite {
    func comparisonLayer(of photo: LotPhoto) -> LotLayer {
        LotLayer.allCases.first { frames($0).contains(where: { $0.file == photo.file }) } ?? .street
    }

    func comparisonFormat(_ photo: LotPhoto) -> String {
        if drawing?.file == photo.file { return "Plan" }
        return comparisonLayer(of: photo).rawValue
    }
}

enum ComparisonMedia: String, CaseIterable {
    case all = "All images", photos = "Photos", aerial = "Aerial", satellite = "Satellite", plans = "Plans"

    func frames(_ site: LotSite) -> [LotPhoto] {
        switch self {
        case .all: site.withDrawings()
        case .photos: site.photos
        case .aerial: site.frames(.aerial)
        case .satellite: site.frames(.satellite)
        case .plans: site.drawing.map { [$0] } ?? []
        }
    }

    func available(in pair: PairAnalysis) -> Bool {
        !frames(pair.a).isEmpty && !frames(pair.b).isEmpty
    }
}

struct AlignedImages: Equatable {
    let a: LotPhoto
    let b: LotPhoto

    func frame(_ side: ComparisonSide) -> LotPhoto { side == .first ? a : b }

    func difference(in pair: PairAnalysis, axis: ComparisonAxis) -> Int {
        axis.mark(b.year, for: pair.b) - axis.mark(a.year, for: pair.a)
    }

    func matchText(_ pair: PairAnalysis, axis: ComparisonAxis) -> String {
        let delta = difference(in: pair, axis: axis)
        if delta == 0 {
            return axis == .calendar ? "Same calendar year" : "Same point relative to \(axis.rawValue.lowercased())"
        }
        let period = pair.years(abs(delta))
        let qualifier = axis == .calendar ? "" : " relative to \(axis.rawValue.lowercased())"
        return "B is \(period) \(delta > 0 ? "later" : "earlier")\(qualifier)"
    }

    func caption(in pair: PairAnalysis, axis: ComparisonAxis) -> String {
        [pair.name(), matchText(pair, axis: axis), pair.title(for: pair.a), a.fullCredit(),
         pair.title(for: pair.b), b.fullCredit()].joined(separator: "\n\n")
    }

    func replacing(_ side: ComparisonSide, with photo: LotPhoto) -> Self {
        side == .first ? Self(a: photo, b: b) : Self(a: a, b: photo)
    }

    func present(in gallery: ComparisonGallery) -> Bool {
        gallery.first.contains(a) && gallery.second.contains(b)
    }
}

struct ComparisonGallery {
    let pair: PairAnalysis
    let axis: ComparisonAxis
    let first: [LotPhoto]
    let second: [LotPhoto]

    init(pair: PairAnalysis, axis: ComparisonAxis, media: ComparisonMedia) {
        self.pair = pair
        self.axis = axis
        first = media.frames(pair.a).sorted(by: Self.precedes)
        second = media.frames(pair.b).sorted(by: Self.precedes)
    }

    nonisolated private static func precedes(_ a: LotPhoto, _ b: LotPhoto) -> Bool {
        a.year == b.year ? a.file < b.file : a.year < b.year
    }

    func frames(_ side: ComparisonSide) -> [LotPhoto] { side == .first ? first : second }

    func sameDates() -> [Int] {
        let left = Set(first.map { axis.mark($0.year, for: pair.a) })
        let right = Set(second.map { axis.mark($0.year, for: pair.b) })
        return left.intersection(right).sorted()
    }

    func nearest(_ side: ComparisonSide, to mark: Int) -> LotPhoto? {
        let year = axis.year(at: mark, for: pair.site(on: side))
        return frames(side).min { abs($0.year - year) < abs($1.year - year) }
    }

    func closest(to mark: Int) -> AlignedImages? {
        guard let a = nearest(.first, to: mark), let b = nearest(.second, to: mark) else { return nil }
        return AlignedImages(a: a, b: b)
    }

    func match(_ image: LotPhoto, on side: ComparisonSide) -> AlignedImages? {
        let mark = axis.mark(image.year, for: pair.site(on: side))
        return closest(to: mark)?.replacing(side, with: image)
    }

    /// Compare the small image sets directly. Prefer equal kinds of imagery
    /// when offsets tie, then the earliest pair in chronological order.
    func closestPair() -> AlignedImages? {
        var best: AlignedImages?
        for a in first {
            for b in second {
                let candidate = AlignedImages(a: a, b: b)
                if let current = best, !better(candidate, than: current) { continue }
                best = candidate
            }
        }
        return best
    }

    private func better(_ next: AlignedImages, than current: AlignedImages) -> Bool {
        let offset = abs(next.difference(in: pair, axis: axis))
        let previous = abs(current.difference(in: pair, axis: axis))
        if offset != previous { return offset < previous }
        let alike = pair.a.comparisonFormat(next.a) == pair.b.comparisonFormat(next.b)
        let prior = pair.a.comparisonFormat(current.a) == pair.b.comparisonFormat(current.b)
        return alike && !prior
    }

    func extremes(latest: Bool) -> AlignedImages? {
        guard let a = latest ? first.last : first.first, let b = latest ? second.last : second.first else { return nil }
        return AlignedImages(a: a, b: b)
    }

    func resolve(_ selection: AlignedImages?, near mark: Int?) -> AlignedImages? {
        if let selection, selection.present(in: self) { return selection }
        if let mark { return closest(to: mark) }
        return closestPair()
    }
}

struct ComparisonImages: View {
    let pair: PairAnalysis
    let axis: ComparisonAxis
    let mark: Int?
    @State private var media = ComparisonMedia.all
    @State private var selected: AlignedImages?
    @State private var mode = RevealMode.divider
    @State private var x = 0.5
    @State private var y = 0.5
    @State private var paired = true
    @State private var expanded = false

    var body: some View {
        let gallery = ComparisonGallery(pair: pair, axis: axis, media: media)
        VStack(alignment: .leading, spacing: Gap.s14) {
            if let images = gallery.resolve(selected, near: mark) {
                options(gallery)
                preview(images)
                revealControls()
                details(images)
                strips(gallery, images)
                credits(images)
            } else { empty() }
        }
        .onChange(of: axis) { _, _ in selected = nil }
        .onChange(of: media) { _, _ in selected = nil }
    }

    private func options(_ gallery: ComparisonGallery) -> some View {
        HStack {
            mediaPicker()
            Spacer()
            suggestions(gallery)
        }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
    }

    private func mediaPicker() -> some View {
        Menu {
            Picker("Shared layers", selection: $media) {
                ForEach(ComparisonMedia.allCases.filter { $0.available(in: pair) }, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }
        } label: { Label(media.rawValue, systemImage: "square.3.layers.3d") }
    }

    private func suggestions(_ gallery: ComparisonGallery) -> some View {
        Menu {
            Button("Closest pair") { selected = gallery.closestPair() }
            Button("Earliest images") { selected = gallery.extremes(latest: false) }
            Button("Latest images") { selected = gallery.extremes(latest: true) }
            if let mark {
                Button("Near \(axis.caption(mark).lowercased())") { selected = gallery.closest(to: mark) }
            }
            if !gallery.sameDates().isEmpty {
                Section("Exact matches") {
                    ForEach(gallery.sameDates(), id: \.self) { date in
                        Button(axis.caption(date)) { selected = gallery.closest(to: date) }
                    }
                }
            }
        } label: { Label("Match", systemImage: "scope") }
    }

    private func preview(_ images: AlignedImages) -> some View {
        canvas(images, pixels: 960)
            .frame(height: 236).clipShape(.rect(cornerRadius: Datum.radius))
            .fullScreenCover(isPresented: $expanded) { largeView(images) }
    }

    private func canvas(_ images: AlignedImages, pixels: Int) -> some View {
        ComparisonPane(first: images.a, last: images.b, split: $x, pixels: pixels, lensY: $y, mode: mode)
            .clipped().accessibilityLabel("Site A, \(images.a.accessibleTitle()). Site B, \(images.b.accessibleTitle())")
    }

    private func largeView(_ images: AlignedImages) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: Gap.s16) {
                    HStack {
                        Text(images.matchText(pair, axis: axis)).font(ArchiveType.control)
                        Spacer()
                        RoundKey(title: "Done", icon: "xmark") { expanded = false }
                    }.insets()
                    canvas(images, pixels: 1600).frame(height: max(220, geo.size.height * 0.56))
                    revealControls().insets()
                    details(images).insets()
                }.padding(.vertical, Datum.gutter)
            }
        }.background(Ink.night).foregroundStyle(Ink.text).tint(Ink.orange)
    }

    private func revealControls() -> some View {
        VStack(spacing: Gap.s8) {
            StudyModes(options: RevealMode.allCases, selection: $mode) { $0.rawValue }
            HStack {
                Slider(value: $x, in: 0...1)
                    .accessibilityLabel(mode == .blend ? "Opacity of A" : "Horizontal reveal")
                RoundKey(title: "Center reveal", icon: "scope") { x = 0.5; y = 0.5 }
            }
            if mode == .lens { Slider(value: $y, in: 0...1).accessibilityLabel("Vertical reveal") }
            Text(mode == .divider ? "Drag the divider. A is on the left, B on the right." : mode.hint)
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func details(_ images: AlignedImages) -> some View {
        HStack {
            Text(images.matchText(pair, axis: axis)).font(ArchiveType.control).foregroundStyle(Ink.mint)
            Spacer()
            ShareLink(item: images.caption(in: pair, axis: axis)).accessibilityLabel("Share both credits")
            if !expanded {
                RoundKey(title: "Expand comparison", icon: "arrow.up.left.and.arrow.down.right") { expanded = true }
            }
        }
    }

    private func strips(_ gallery: ComparisonGallery, _ images: AlignedImages) -> some View {
        VStack(alignment: .leading, spacing: Gap.s14) {
            Toggle("Match the other site automatically", isOn: $paired).font(ArchiveType.secondary)
            ForEach(ComparisonSide.allCases) { side in
                ComparisonStrip(site: pair.site(on: side), side: side, axis: axis,
                                frames: gallery.frames(side), current: images.frame(side)) { photo in
                    selected = paired ? gallery.match(photo, on: side) : images.replacing(side, with: photo)
                }
            }
        }
    }

    private func credits(_ images: AlignedImages) -> some View {
        DisclosureGroup("Sources & credits") {
            ForEach(ComparisonSide.allCases) { side in
                CreditPlate(photo: images.frame(side))
            }.padding(.top, Gap.s10)
        }
    }

    @ViewBuilder private func empty() -> some View {
        if media != .all {
            Button("Show all images") { media = .all }
        } else {
            LotHint(icon: "photo", headline: "No image pair",
                    detail: "Both records need an image. Choose a different site or add a photo to a personal record.")
        }
    }
}

private struct ComparisonStrip: View {
    @Environment(LotCoordinator.self) private var navigator
    @Environment(LotNotebook.self) private var book
    let site: LotSite
    let side: ComparisonSide
    let axis: ComparisonAxis
    let frames: [LotPhoto]
    let current: LotPhoto
    let choose: (LotPhoto) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            heading()
            filmstrip()
            caption()
            actions()
        }.padding(Datum.gutter).plate()
    }

    private func heading() -> some View {
        HStack {
            side.marker()
            Text(site.name).font(ArchiveType.control)
            Spacer()
            Text(current.yearLabel()).font(ArchiveType.numericHeading).foregroundStyle(side.color())
        }
    }

    private func filmstrip() -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: Gap.s9) {
                    ForEach(frames) { photo in thumbnail(photo).id(photo.file) }
                }
            }.scrollIndicators(.hidden)
                .onChange(of: current.file, initial: true) { _, file in reader.scrollTo(file, anchor: .center) }
        }
    }

    private func thumbnail(_ photo: LotPhoto) -> some View {
        let selected = current.file == photo.file
        return Button { choose(photo) } label: {
            LotImage(file: photo.file, pixels: 240).frame(width: 80, height: 66)
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { Text(photo.yearLabel()).font(Datum.label).padding(Gap.s7) }
                .clipShape(.rect(cornerRadius: Corner.r9))
                .overlay(RoundedRectangle(cornerRadius: Corner.r9).strokeBorder(selected ? side.color() : Ink.rule, lineWidth: selected ? 3 : 1))
        }.buttonStyle(LotPress()).accessibilityLabel(photo.accessibleTitle()).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func caption() -> some View {
        VStack(alignment: .leading, spacing: Gap.s5) {
            let mark = axis.mark(current.year, for: site)
            Text("\(site.comparisonFormat(current)) · \(axis.caption(mark))").font(ArchiveType.detailStrong)
            Text(current.caption).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }
    }

    private func actions() -> some View {
        let saved = book.hasFrame(current.file)
        return HStack {
            Button("View image", systemImage: "photo") { navigator.view(site, site.comparisonLayer(of: current), current) }
                .font(ArchiveType.control)
            Spacer()
            RoundKey(title: saved ? "Remove saved image" : "Save image", icon: saved ? "bookmark.fill" : "bookmark", active: saved) {
                book.toggleFrame(current.file)
            }
            RoundKey(title: "Write note", icon: "square.and.pencil") { navigator.annotate(site, frame: current.file) }
        }
    }
}
