import SwiftUI

struct LotLaunch: View {
    @Environment(\.researchReduceMotion) private var quiet
    @State private var started = Date()

    var body: some View {
        ZStack {
            LotBackdrop()
            // Only the mark advances during disk access. Loading never waits for the animation.
            TimelineView(.animation(minimumInterval: Datum.Motion.sampleInterval, paused: quiet)) { clock in
                let elapsed = clock.date.timeIntervalSince(started)
                let progress = quiet ? 1 : min(1, max(0, elapsed / Datum.Motion.scanDuration))
                mark(progress)
            }
        }
    }
    private func mark(_ progress: CGFloat) -> some View {
        VStack(spacing: Gap.s21) {
            ZStack {
                AfterlotMark().opacity(0.18)
                AfterlotMark().mask(alignment: .bottom) {
                    Rectangle().scaleEffect(y: progress, anchor: .bottom)
                }
                scanBeam(progress)
            }.frame(width: 132, height: 132)
            Text("Afterlot").font(ArchiveType.wordmark).tracking(LetterSpacing.wordmark).foregroundStyle(Ink.text)
            ticker(progress)
        }
    }
    private func scanBeam(_ progress: CGFloat) -> some View {
        Capsule().fill(Ink.orange).frame(width: 185, height: 2)
            .shadow(color: Datum.scanShadow, radius: Datum.softShadowRadius)
            .offset(y: 66 - Datum.Motion.scanTravel * progress).opacity(1 - progress)
    }
    private func ticker(_ progress: CGFloat) -> some View {
        HStack(spacing: Gap.s4) {
            ForEach(0..<26, id: \.self) { i in
                Rectangle().frame(width: 2, height: i.isMultiple(of: 5) ? 14 : 7)
            }
        }.foregroundStyle(Ink.rule)
            .overlay(alignment: .leading) {
                Rectangle().fill(Ink.orange).frame(width: 152 * progress, height: 2)
            }.accessibilityHidden(true)
    }
}

struct LotTour: View {
    @Environment(LotNotebook.self) private var book
    @Environment(LotArchive.self) private var archive
    @Environment(\.researchReduceMotion) private var quiet
    @State private var page = 0
    @Namespace private var tourProgress
    let complete: () -> Void

    var body: some View {
        VStack(spacing: Gap.s14) {
            top()
            TabView(selection: $page) {
                tourPage(0, title: "Inside the old\nPackard plant", copy: "Explore a Detroit factory in 3D. Save the site to your Library to revisit its photos, plans and history.").tag(0)
                tourPage(1, title: "See the lot\nchange shape", copy: "Choose Compare and drag the divider across two years. Switch between street photographs, aerial views and satellite images.").tag(1)
                tourPage(2, title: "Build your own\ntimeline", copy: "Save a date from a site history, then add your own events and observations. Everything you write stays on this device until you share it.").tag(2)
            }.tabViewStyle(.page(indexDisplayMode: .never))
            bottom()
        }.padding(.vertical, Datum.gutter).background { LotBackdrop() }
    }

    private func top() -> some View {
        HStack {
            AfterlotMark().frame(width: 32)
            Text("Afterlot").font(Datum.heading).tracking(LetterSpacing.tour)
            Spacer()
            Button("Skip tour", action: complete).foregroundStyle(Ink.muted).frame(minHeight: Datum.minimumTarget)
        }.insets().overlay(alignment: .bottom) {
            HStack(spacing: Gap.s4) {
                ForEach(0..<3, id: \.self) { segment in
                    Capsule().fill(Ink.rule)
                        .frame(width: Datum.tourTrackWidth, height: Datum.tourTrackHeight)
                        .overlay {
                            if segment == page {
                                Capsule().fill(Ink.orange)
                                    .matchedGeometryEffect(id: "currentPage", in: tourProgress)
                            }
                        }
                }
            }
            .animation(quiet ? nil : Datum.Motion.tracker, value: page)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func tourPage(_ index: Int, title: String, copy: String) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    sample(index).frame(height: max(175, geo.size.height * 0.51))
                        .clipShape(.rect(cornerRadius: Corner.r24))
                    Text("0\(index + 1)   /   03").eyebrow(tint: Ink.orange)
                    Text(title).font(Datum.title).tracking(LetterSpacing.title).fixedSize(horizontal: false, vertical: true)
                    Text(copy).font(ArchiveType.body).lineSpacing(Gap.s4).foregroundStyle(Ink.muted)
                }.insets()
            }.scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func sample(_ index: Int) -> some View {
        switch index {
        case 0:
            Color.clear.overlay {
                Image("FactoryPrint").resizable().scaledToFill()
                    .visualEffect { [quiet, zoom = Datum.Motion.printZoom] image, geometry in
                        let offset = geometry.frame(in: .scrollView(axis: .vertical)).minY
                        let pull = min(1, max(0, offset / max(geometry.size.height, 1)))
                        return image.scaleEffect(quiet ? 1 : 1 + zoom * pull, anchor: .bottom)
                    }
                    .accessibilityHidden(true)
            }.clipped()
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { caption("East Grand Boulevard", "Detroit · Illustration") }
        case 1:
            if let site = archive.site("randall"), let first = site.aerial?.first, let last = site.aerial?.last {
                TourSplit(first: first, last: last)
            }
        default:
            LotImage(file: "kings-2015.jpg", pixels: 1200)
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { caption("Kings Theatre", "Brooklyn · 2015") }
        }
    }
    private func caption(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: Gap.s5) {
            Text(title).font(ArchiveType.headline)
            Text(detail).eyebrow(tint: Ink.orange)
        }.padding(Gap.s18)
    }
    private func bottom() -> some View {
        HStack(spacing: Datum.gutter) {
            if page > 0 { RoundKey(title: "Previous", icon: "chevron.left", action: previous) }
            if page == 0 {
                RoundKey(title: book.has("packard") ? "Remove Packard bookmark" : "Save Packard to Library",
                         icon: book.has("packard") ? "bookmark.fill" : "bookmark", active: book.has("packard")) {
                    book.toggle("packard")
                }
            }
            Button(action: next) {
                Label(page < 2 ? "Continue" : "Explore archive", systemImage: "arrow.right")
                    .labelStyle(.titleAndIcon)
            }.buttonStyle(LotPrimaryStyle())
        }.insets()
    }
    private func previous() { withAnimation(quiet ? nil : Datum.Motion.paging) { page -= 1 } }
    private func next() {
        if page == 2 { complete() }
        else { withAnimation(quiet ? nil : Datum.Motion.paging) { page += 1 } }
    }
}

struct TourSplit: View {
    let first: LotPhoto
    let last: LotPhoto
    @State private var split = 0.48
    var body: some View {
        ComparisonPane(first: first, last: last, split: $split)
    }
}
