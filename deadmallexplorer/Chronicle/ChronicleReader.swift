import SwiftUI
import UniformTypeIdentifiers
import CoreTransferable

nonisolated extension ChronicleVolume: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: { $0.shareText() })
    }
}

struct ChronicleReader: View {
    @Environment(LotCoordinator.self) private var navigation
    @Environment(ChronicleLedger.self) private var ledger
    @Environment(LotArchive.self) private var archive
    @Environment(\.dismiss) private var dismiss
    @Environment(\.researchReduceMotion) private var reduceMotion
    @State private var desk = ChronicleDesk()
    @State private var newestFirst = false
    @State private var scope = ChronicleScope()
    @State private var refining = false
    @State private var export: ChronicleTable?
    @State private var exporting = false
    @State private var jsonExport = false
    @State private var exportFailed = false
    let id: UUID

    var body: some View {
        @Bindable var router = desk
        Group {
            if let book = ledger.volume(id) {
                let visible = scope.apply(to: book, in: archive)
                history(book, visible: visible)
                    .toolbar { actions(book, visible: visible) }
                    .sheet(isPresented: $refining) { ChronicleRefinement(book: book, scope: $scope) }
                    .onChange(of: book.entries.count) { old, new in
                        if new > old || new == 0 { clearFilters() }
                    }
                    .fileExporter(isPresented: $exporting, document: export, contentType: .commaSeparatedText,
                                  defaultFilename: exportName(book), onCompletion: exportFinished)
            } else {
                Ink.clear.onAppear { dismiss() }
            }
        }
        .lotSurface().navigationTitle("Timeline").toolbar(.visible, for: .navigationBar)
        .fileExporter(isPresented: $jsonExport,
                      document: ledger.volume(id).map { TimelinePackage(timelines: [$0]) },
                      contentType: .json, defaultFilename: "Timeline", onCompletion: exportFinished)
        .sheet(item: $router.sheet) { ChroniclePaper(presentation: $0, desk: desk) }
        .chronicleWriteFailure($router.failure)
        .chronicleRemovePrompt($router.deleteVolume, remove: ledger.delete)
        .alert("Remove event?", isPresented: removingEvent(), presenting: desk.deleteEntry) { event in
            Button("Remove", role: .destructive) { removeEntry(event) }
            Button("Cancel", role: .cancel) {}
        } message: { event in
            Text("“\(event.title)” will be removed from this timeline.")
        }
        .alert("Couldn’t export the table", isPresented: $exportFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Choose another location or try sharing the timeline as text.")
        }
    }

    private func history(_ book: ChronicleVolume, visible: ChronicleVolume) -> some View {
        let entries = visible.ordered(newestFirst)
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    summary(visible).padding(.bottom, Gap.s18)
                    if scope.active() {
                        appliedFilters(book).padding(.bottom, Gap.s18)
                    } else {
                        creationTools(book).padding(.bottom, Gap.s18)
                    }
                    if entries.isEmpty {
                        if scope.active() { noResults() }
                        else { emptyHistory() }
                    } else {
                        eventTools(entries, in: reader).padding(.bottom, Datum.gutter)
                        ForEach(entries) { event in
                            ChronicleMilestone(
                                item: event, first: entries.first?.id == event.id,
                                last: entries.last?.id == event.id,
                                edit: { desk.sheet = .write(book, event) },
                                delete: { desk.deleteEntry = event }
                            )
                            .id(event.id)
                        }
                    }
                }
                .insets().padding(.top, Datum.gutter).padding(.bottom, Gap.s30)
            }
        }
    }

    private func appliedFilters(_ book: ChronicleVolume) -> some View {
        HStack(spacing: Gap.s8) {
            Button(action: refine) {
                VStack(alignment: .leading, spacing: Gap.s6) {
                    Label("Filtered selection", systemImage: "line.3.horizontal.decrease.circle.fill")
                        .font(ArchiveType.control).foregroundStyle(Ink.orange)
                    Text(scope.descriptor(book)).font(ArchiveType.detail).foregroundStyle(Ink.text)
                        .multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("Clear", action: clearFilters).font(ArchiveType.control)
                .frame(minHeight: Datum.minimumTarget).accessibilityLabel("Clear filters")
        }.padding(Gap.s14).plate()
    }

    private func noResults() -> some View {
        LotHint(icon: "line.3.horizontal.decrease.circle", headline: "No events match",
                detail: "Clear the filters to see the rest of the timeline.")
    }

    private func refine() { refining = true }

    private func clearFilters() { scope = ChronicleScope() }

    private func summary(_ book: ChronicleVolume) -> some View {
        VStack(alignment: .leading, spacing: Gap.s11) {
            if book.pinned {
                Label("Pinned", systemImage: "pin.fill").eyebrow(tint: Ink.orange)
            }
            Text(book.title).font(ArchiveType.displayBold).tracking(LetterSpacing.timeline).accessibilityAddTraits(.isHeader)
            if !book.description.isEmpty {
                Text(book.description).font(ArchiveType.secondary).lineSpacing(Gap.s3).foregroundStyle(Ink.muted)
            }
            if !book.entries.isEmpty { ChronicleRuler(book: book) }
        }
    }

    private func creationTools(_ book: ChronicleVolume) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.s10) { creationButtons(book) }
            VStack(spacing: Gap.s10) { creationButtons(book) }
        }
    }

    @ViewBuilder private func creationButtons(_ book: ChronicleVolume) -> some View {
        Button { desk.sheet = .write(book, nil) } label: {
            Label("Add event", systemImage: "plus").fixedSize(horizontal: true, vertical: false)
        }.buttonStyle(LotPrimaryStyle())
        if canCopy(into: book) {
            Button { desk.sheet = .add(book) } label: {
                Label("Copy records", systemImage: "doc.on.doc")
                    .font(ArchiveType.control)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, minHeight: Datum.buttonHeight).foregroundStyle(Ink.text)
                    .plate(Ink.raised, radius: Datum.primaryRadius)
            }.buttonStyle(LotPress()).accessibilityHint("Select dated events from another site")
        }
    }

    private func canCopy(into book: ChronicleVolume) -> Bool {
        archive.sites.contains { !book.missing($0.events, at: $0).isEmpty }
    }

    private func emptyHistory() -> some View {
        LotHint(
            icon: "calendar.badge.plus", headline: "Add the first date",
            detail: "Write a note or copy a site record. Events sort by year as the timeline grows."
        ).plate()
    }

    private func eventTools(_ entries: [ChronicleEntry], in reader: ScrollViewProxy) -> some View {
        HStack {
            if entries.count > 1 {
                yearJump(entries, in: reader)
                Spacer(minLength: Gap.s4)
                Button(action: reverseOrder) {
                    Label(newestFirst ? "Newest first" : "Oldest first", systemImage: newestFirst ? "arrow.down" : "arrow.up")
                        .foregroundStyle(Ink.muted)
                }.accessibilityHint("Reverse event order")
            } else {
                Text("Event").eyebrow()
            }
        }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
    }

    private func yearJump(_ entries: [ChronicleEntry], in reader: ScrollViewProxy) -> some View {
        Menu {
            ForEach(entries) { event in
                Button(event.summaryTitle()) { jump(to: event, in: reader) }
            }
        } label: {
            Label("Jump to date", systemImage: "calendar")
                .foregroundStyle(Ink.orange)
        }
    }

    private func jump(to entry: ChronicleEntry, in reader: ScrollViewProxy) {
        withAnimation(reduceMotion ? nil : Datum.Motion.editing) {
            reader.scrollTo(entry.id, anchor: .top)
        }
    }

    private func reverseOrder() { newestFirst.toggle() }

    @ToolbarContentBuilder private func actions(_ book: ChronicleVolume, visible: ChronicleVolume) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !book.entries.isEmpty { filterButton() }
            if !visible.entries.isEmpty || !scope.active() { shareButton(visible) }
            Menu {
                if !visible.entries.isEmpty {
                    Button(exportTitle(), systemImage: "tablecells") { startExport(visible) }
                }
                Button("Export timeline as JSON", systemImage: "doc.badge.arrow.up") { jsonExport = true }
                Button("Undo edit", systemImage: "arrow.uturn.backward") {
                    desk.commit { try ledger.step(book.id, redo: false) }
                }.disabled(!ledger.canUndo(book.id))
                Button("Redo edit", systemImage: "arrow.uturn.forward") {
                    desk.commit { try ledger.step(book.id, redo: true) }
                }.disabled(!ledger.canRedo(book.id))
                Divider()
                ChronicleBookActions(book: book, desk: desk, duplicate: navigation.openTimeline)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Timeline actions")
        }
    }

    private func filterButton() -> some View {
        Button(action: refine) {
            Image(systemName: scope.active() ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }.accessibilityLabel("Filter events")
    }

    private func shareButton(_ book: ChronicleVolume) -> some View {
        ShareLink(item: book, subject: Text(book.title), preview: SharePreview(book.title)) {
            Image(systemName: "square.and.arrow.up")
        }.accessibilityLabel(scope.active() ? "Share filtered events" : "Share timeline as text")
    }

    private func removingEvent() -> Binding<Bool> {
        Binding(get: { desk.deleteEntry != nil }, set: { if !$0 { desk.deleteEntry = nil } })
    }

    private func removeEntry(_ event: ChronicleEntry) {
        guard let book = ledger.volume(id) else { return }
        desk.commit { try ledger.remove(event, in: book) }
    }

    private func exportTitle() -> String {
        scope.active() ? "Export selection as CSV" : "Export CSV"
    }

    private func startExport(_ book: ChronicleVolume) {
        export = ChronicleTable(book)
        exporting = true
    }

    private func exportName(_ book: ChronicleVolume) -> String {
        let title = book.title.components(separatedBy: CharacterSet(charactersIn: "/:\\\n")).joined(separator: "-")
        return String(title.prefix(50))
    }

    private func exportFinished(_ result: Result<URL, Error>) {
        export = nil
        if case .failure(let error) = result, (error as NSError).code != NSUserCancelledError {
            exportFailed = true
        }
    }
}

private struct ChronicleRuler: View {
    let book: ChronicleVolume

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            HStack(alignment: .firstTextBaseline) {
                Text(book.span()).font(ArchiveType.period)
                    .foregroundStyle(Ink.orange)
                Spacer(minLength: Gap.s6)
                Text(book.countLabel()).font(ArchiveType.secondaryMedium)
            }
            if let duration = book.duration() {
                Canvas { context, size in
                    ticks(in: &context, size: size)
                    markers(in: &context, size: size)
                }
                .frame(height: 32).accessibilityHidden(true)
                HStack {
                    Text(duration).eyebrow()
                    Spacer(minLength: Gap.s6)
                    legend()
                }
            }
        }.padding(Gap.s16).plate()
    }

    @ViewBuilder private func legend() -> some View {
        if book.entries.contains(where: \.proposal) {
            Label("Proposal", systemImage: "diamond.fill")
                .font(ArchiveType.detailMedium).foregroundStyle(Ink.mint)
        }
    }

    private func ticks(in context: inout GraphicsContext, size: CGSize) {
        let width = max(size.width - 16, 0)
        var guide = Path()
        guide.move(to: CGPoint(x: 8, y: 8))
        guide.addLine(to: CGPoint(x: 8 + width, y: 8))
        context.stroke(guide, with: .color(Ink.orange.opacity(0.65)), lineWidth: 2)
        var marks = Path()
        for index in 0...40 {
            let x = 8 + width * CGFloat(index) / 40
            marks.move(to: CGPoint(x: x, y: 20))
            marks.addLine(to: CGPoint(x: x, y: index.isMultiple(of: 5) ? 31 : 25))
        }
        context.stroke(marks, with: .color(Ink.muted.opacity(0.57)))
    }

    private func markers(in context: inout GraphicsContext, size: CGSize) {
        guard let first = book.entries.first, let last = book.entries.last, first.year != last.year else { return }
        for item in book.entries {
            let position = CGFloat(item.year - first.year) / CGFloat(last.year - first.year)
            let x = 8 + position * max(size.width - 16, 0)
            let mark = symbol(x: x, proposal: item.proposal)
            context.fill(mark, with: .color(item.proposal ? Ink.mint : Ink.orange))
            context.stroke(mark, with: .color(Ink.panel), lineWidth: 1.5)
        }
    }

    private func symbol(x: CGFloat, proposal: Bool) -> Path {
        if !proposal { return Path(ellipseIn: CGRect(x: x - 6, y: 2, width: 12, height: 12)) }
        var shape = Path()
        shape.move(to: CGPoint(x: x, y: 0))
        shape.addLine(to: CGPoint(x: x + 8, y: 8))
        shape.addLine(to: CGPoint(x: x, y: 16))
        shape.addLine(to: CGPoint(x: x - 8, y: 8))
        shape.closeSubpath()
        return shape
    }
}
