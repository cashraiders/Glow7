import SwiftUI

struct ChronicleTicket: Hashable {
    let volume: UUID
}

extension LotCoordinator {
    func openTimeline(_ id: UUID) {
        timelines = NavigationPath([ChronicleTicket(volume: id)])
        select(.timelines)
    }
}

struct ChronicleShelf: View {
    @Environment(LotCoordinator.self) private var navigation
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @State private var desk = ChronicleDesk()
    @State private var search = ""
    @State private var matchingIDs: Set<UUID>?
    @State private var order = ChronicleOrder.recent

    private struct SearchKey: Equatable {
        let term: String
        let revision: Int
    }

    var body: some View {
        @Bindable var router = desk
        let key = SearchKey(term: search.trimmed(), revision: ledger.revision)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s18) {
                header()
                DeskTimelineStrip()
                if ledger.count == 0 { startingPoints() }
                else { library() }
            }
            .insets().padding(.top, Datum.gutter).padding(.bottom, Gap.s32)
        }
        .lotSurface().toolbar(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
        .navigationDestination(for: ChronicleTicket.self) { ticket in
            ChronicleReader(id: ticket.volume)
        }
        .sheet(item: $router.sheet, onDismiss: openCreated) {
            ChroniclePaper(presentation: $0, desk: desk)
        }
        .chronicleWriteFailure($router.failure)
        .chronicleRemovePrompt($router.deleteVolume, remove: ledger.delete)
        .task(id: key) {
            guard !key.term.isEmpty else { matchingIDs = nil; return }
            let ids = await ledger.matchingIDs(key.term)
            if !Task.isCancelled { matchingIDs = ids }
        }
        .onChange(of: ledger.count) { old, new in
            if new > old || new == 0 { search = "" }
        }
    }

    private func openCreated() {
        if let id = desk.takeCreated() { navigation.openTimeline(id) }
    }

    private func header() -> some View {
        HStack {
            VStack(alignment: .leading, spacing: Gap.s5) {
                Text(headerDetail()).eyebrow(tint: Ink.orange)
                Text("Timelines").font(Datum.title).tracking(LetterSpacing.title).accessibilityAddTraits(.isHeader)
            }
            Spacer()
            if ledger.count > 0 {
                Button(action: beginTimeline) {
                    Image(systemName: "plus").font(ArchiveType.panelTitle)
                        .frame(width: Datum.addButtonSize, height: Datum.addButtonSize).foregroundStyle(Ink.night)
                        .background(Ink.orange, in: Circle())
                }
                .buttonStyle(LotPress()).accessibilityLabel("New timeline")
            }
        }
    }

    private func headerDetail() -> String {
        if ledger.count == 0 { return "Personal archive" }
        return [ChronicleWords.volumes(ledger.count), ChronicleWords.events(ledger.totalEntries())].joined(separator: " · ")
    }

    private func beginTimeline() { desk.sheet = .start(nil) }

    @ViewBuilder private func startingPoints() -> some View {
        let options = archive.sites.filter { !$0.events.isEmpty }
        introduction()
        if !options.isEmpty {
            LotSection(title: "Start from a site").padding(.top, Gap.s6)
            ForEach(options) { site in
                Button { desk.sheet = .start(site) } label: {
                    ChronicleSiteLine(site: site, action: "plus")
                }
                .buttonStyle(LotPress())
                .accessibilityHint("Create a timeline from this site’s events")
            }
        }
    }

    private func introduction() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ChronicleFilmstrip(photos: firstPair()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Datum.gutter) {
                Text("Trace a site’s history").font(Datum.heading).tracking(LetterSpacing.heading)
                Text("Combine dated records with your own notes, attach photos and share the sequence.")
                    .font(ArchiveType.secondary).foregroundStyle(Ink.muted).lineSpacing(Gap.s3)
                    .fixedSize(horizontal: false, vertical: true)
                Button(action: beginTimeline) {
                    Label("New timeline", systemImage: "plus")
                }
                .buttonStyle(LotPrimaryStyle()).padding(.top, Gap.s5)
            }
            .padding(Gap.s18)
        }
        .plate().clipShape(.rect(cornerRadius: Datum.radius))
    }

    private func firstPair() -> [LotPhoto] {
        for site in archive.sites {
            if let pair = site.photographicPair() { return [pair.0, pair.1] }
            let dated = site.photos.sorted { $0.year < $1.year }
            if let a = dated.first, let b = dated.last, a.year != b.year { return [a, b] }
        }
        return Array(archive.sites.compactMap { $0.photos.first }.prefix(2)).sorted { $0.year < $1.year }
    }

    @ViewBuilder private func library() -> some View {
        let results = ledger.find(matching: matchingIDs, order: order)
        LotSearch(query: $search, hint: "Title, site, note or year")
        HStack {
            Text(search.isEmpty ? "Your timelines" : "Results").eyebrow()
            Spacer(minLength: Gap.s4)
            sortMenu()
        }
        if results.isEmpty {
            LotHint(icon: "magnifyingglass", headline: "No matching timelines", detail: "Try a different year or a shorter search.")
            Button("Clear search") { search = "" }
                .frame(maxWidth: .infinity).font(ArchiveType.headline)
        }
        ForEach(results) { book in
            Button { navigation.openTimeline(book.id) } label: {
                ChronicleCover(book: book)
            }
            .buttonStyle(LotPress())
            .accessibilityLabel(book.title).accessibilityValue(book.countLabel() + ", " + book.span())
            .contextMenu { ChronicleBookActions(book: book, desk: desk, duplicate: navigation.openTimeline) }
        }
    }

    private func sortMenu() -> some View {
        Menu {
            Picker("Sort timelines", selection: $order) {
                ForEach(ChronicleOrder.allCases, id: \.self) { choice in
                    Text(choice.rawValue).tag(choice)
                }
            }
        } label: {
            Label(order.rawValue, systemImage: "arrow.up.arrow.down")
                .font(ArchiveType.control).foregroundStyle(Ink.orange)
                .frame(minHeight: Datum.minimumTarget)
        }
        .accessibilityLabel("Sort timelines").accessibilityValue(order.rawValue)
    }
}

private struct ChronicleFilmstrip: View {
    let photos: [LotPhoto]

    var body: some View {
        ZStack {
            Ink.raised.opacity(0.7)
            SurveyGrid(step: 16).foregroundStyle(Ink.muted.opacity(0.22))
            HStack(spacing: 0) {
                frame(0, angle: -7, symbol: "building.2.fill")
                frame(1, angle: 6, symbol: "building.columns.fill")
            }.padding(.horizontal, Gap.s22)
            Image(systemName: "arrow.right").font(ArchiveType.headlineBold)
                .frame(width: 36, height: 36)
                .foregroundStyle(Ink.night).background(Ink.orange, in: Circle())
                .overlay(Circle().strokeBorder(Ink.panel, lineWidth: 3))
        }.frame(height: 152)
    }

    private func frame(_ index: Int, angle: Double, symbol: String) -> some View {
        ZStack(alignment: .bottomLeading) {
            if photos.indices.contains(index) {
                let photo = photos[index]
                LotImage(file: photo.file, pixels: 420)
                Text(String(photo.year)).font(Datum.label).foregroundStyle(Ink.text)
                    .padding(.horizontal, Gap.s8).padding(.vertical, Gap.s4)
                    .background(Ink.shade.opacity(0.9), in: .rect(cornerRadius: Corner.r4))
                    .padding(Gap.s7)
            } else {
                Ink.panel.overlay { Image(systemName: symbol).font(ArchiveType.display).foregroundStyle(Ink.orange) }
            }
        }
        .frame(maxWidth: 176).frame(height: 96).clipped()
        .overlay(Rectangle().strokeBorder(Ink.text, lineWidth: 3))
        .rotationEffect(.degrees(angle))
    }
}

private struct ChronicleCover: View {
    @Environment(LotArchive.self) private var archive
    let book: ChronicleVolume

    var body: some View {
        VStack(alignment: .leading, spacing: Datum.gutter) {
            HStack(spacing: Gap.s13) {
                art().frame(width: 76, height: 80).clipShape(.rect(cornerRadius: Corner.r13))
                VStack(alignment: .leading, spacing: Gap.s6) {
                    dateLabel()
                    Text(book.title).font(ArchiveType.headline).lineLimit(3)
                    let summary = book.summary()
                    if !summary.isEmpty && summary != book.title {
                        Text(summary).font(ArchiveType.detail).foregroundStyle(Ink.muted).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(ArchiveType.detailBold).foregroundStyle(Ink.muted)
            }
            Divider().overlay(Ink.rule)
            HStack {
                Label(book.countLabel(), systemImage: "point.3.connected.trianglepath.dotted")
                Spacer()
                Text(book.updated, format: .dateTime.month(.abbreviated).day().year())
                    .accessibilityLabel("Edited \(book.updated.formatted(date: .abbreviated, time: .omitted))")
            }.font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
        .padding(Gap.s15).plate().multilineTextAlignment(.leading)
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }

    @ViewBuilder private func art() -> some View {
        if let file = book.cover(in: archive) {
            LotImage(file: file, pixels: 240)
        } else {
            Ink.raised.overlay {
                SurveyGrid(step: 12).foregroundStyle(Ink.muted.opacity(0.25))
                Image(systemName: "calendar").font(ArchiveType.title).foregroundStyle(Ink.orange)
            }
        }
    }

    private func dateLabel() -> some View {
        HStack(spacing: Gap.s7) {
            if book.pinned { Image(systemName: "pin.fill").accessibilityLabel("Pinned") }
            Text(book.span())
        }.eyebrow(tint: Ink.orange)
    }
}
