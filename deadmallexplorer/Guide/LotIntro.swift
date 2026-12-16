import SwiftUI

struct LotLaunch: View {
    @Environment(\.accessibilityReduceMotion) private var quiet
    @State private var progress = 0.0

    var body: some View {
        ZStack {
            LotBackdrop()
            VStack(spacing: 21) {
                ZStack {
                    AfterlotMark().opacity(0.18)
                    AfterlotMark().mask(alignment: .bottom) {
                        Rectangle().scaleEffect(y: progress, anchor: .bottom)
                    }
                    scanBeam()
                }.frame(width: 132, height: 132)
                Text("Afterlot").font(.system(size: 43, weight: .bold)).tracking(-1.6).foregroundStyle(.white)
                ticker()
            }.onAppear(perform: start)
        }
    }
    private func start() {
        withAnimation(quiet ? nil : .easeInOut(duration: 1.18)) { progress = 1 }
    }
    private func scanBeam() -> some View {
        Capsule().fill(Ink.orange).frame(width: 185, height: 2)
            .shadow(color: Ink.ember, radius: 8)
            .offset(y: 66 - 140 * progress).opacity(1 - progress)
    }
    private func ticker() -> some View {
        HStack(spacing: 4) {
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
    @Environment(LotArchive.self) private var archive
    @Environment(\.accessibilityReduceMotion) private var quiet
    @State private var page = 0
    let complete: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            top()
            TabView(selection: $page) {
                tourPage(0, title: "Step inside a\nclosed building", copy: "Open a site to see its original use, the year it closed and photographs of what came next. Bookmark it to return later.").tag(0)
                tourPage(1, title: "See the lot\nchange shape", copy: "Choose Compare and drag the divider across two years. Switch between street photographs, aerial views and satellite images.").tag(1)
                tourPage(2, title: "Build your own\ntimeline", copy: "Save a date from a site history, then add your own events and observations. Everything you write stays on this device until you share it.").tag(2)
            }.tabViewStyle(.page(indexDisplayMode: .never))
            bottom()
        }.padding(.vertical, 12).background { LotBackdrop() }
    }

    private func top() -> some View {
        HStack {
            AfterlotMark().frame(width: 32)
            Text("Afterlot").font(Datum.heading).tracking(-0.7)
            Spacer()
            Button("Skip tour", action: complete).foregroundStyle(Ink.muted)
        }.insets()
    }

    private func tourPage(_ index: Int, title: String, copy: String) -> some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sample(index).frame(height: max(175, geo.size.height * 0.51))
                        .clipShape(.rect(cornerRadius: 24))
                    Text("0\(index + 1)   /   03").eyebrow(tint: Ink.orange)
                    Text(title).font(Datum.title).tracking(-0.9).fixedSize(horizontal: false, vertical: true)
                    Text(copy).font(.body).lineSpacing(4).foregroundStyle(Ink.muted)
                }.insets()
            }.scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func sample(_ index: Int) -> some View {
        switch index {
        case 0:
            LotImage(file: "central-2009.jpg", pixels: 1200)
                .overlay(Datum.veil)
                .overlay(alignment: .bottomLeading) { caption("Michigan Central Station", "Detroit · 2009") }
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
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.headline)
            Text(detail).eyebrow(tint: Ink.orange)
        }.padding(18)
    }
    private func bottom() -> some View {
        HStack(spacing: 12) {
            if page > 0 { RoundKey(title: "Previous", icon: "chevron.left", action: previous) }
            Button(action: next) {
                Label(page < 2 ? "Continue" : "Explore archive", systemImage: "arrow.right")
                    .labelStyle(.titleAndIcon)
            }.buttonStyle(LotPrimaryStyle())
        }.insets()
    }
    private func previous() { withAnimation(quiet ? nil : .easeInOut) { page -= 1 } }
    private func next() {
        if page == 2 { complete() }
        else { withAnimation(quiet ? nil : .easeInOut) { page += 1 } }
    }
}

struct TourSplit: View {
    let first: LotPhoto
    let last: LotPhoto
    @State private var split = 0.48
    var body: some View {
        ComparisonPane(first: first, last: last, split: $split, blend: false)
    }
}
