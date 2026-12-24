import SwiftUI
import UniformTypeIdentifiers

enum ComparisonChapter: String, CaseIterable {
    case use = "Operating years", stories = "Site histories", measures = "Measures", events = "Events"
    case illustrations = "Image pairs", references = "History sources", evidence = "Documentation gaps"

    func symbol() -> String {
        switch self {
        case .use: "hourglass"
        case .stories: "text.book.closed"
        case .measures: "chart.bar"
        case .events: "calendar"
        case .illustrations: "photo.on.rectangle"
        case .references: "books.vertical"
        case .evidence: "magnifyingglass"
        }
    }

    func available(_ pair: PairAnalysis) -> Bool {
        switch self {
        case .illustrations: ComparisonMedia.all.available(in: pair)
        case .stories: !pair.a.story.isEmpty || !pair.b.story.isEmpty
        case .events: !pair.a.events.isEmpty || !pair.b.events.isEmpty
        case .references: !pair.a.sourceLinks().isEmpty || !pair.b.sourceLinks().isEmpty
        default: true
        }
    }
}

enum ComparisonTemplate: String, CaseIterable {
    case brief = "Brief", history = "History", evidence = "Evidence", complete = "Full"

    func chapters() -> Set<ComparisonChapter> {
        switch self {
        case .brief: [.use, .measures, .references]
        case .history: [.use, .stories, .events, .references]
        case .evidence: [.illustrations, .references, .evidence]
        case .complete: Set(ComparisonChapter.allCases)
        }
    }
}

struct ComparisonReport {
    let pair: PairAnalysis
    var title = ""
    var chapters = ComparisonTemplate.brief.chapters()
    var axis = ComparisonAxis.calendar
    var includeDetails = true
    var alignedOnly = false
    var changedOnly = false

    mutating func apply(_ template: ComparisonTemplate) {
        chapters = template.chapters()
        includeDetails = true
        alignedOnly = false
        changedOnly = false
    }

    mutating func toggle(_ chapter: ComparisonChapter) {
        if chapters.contains(chapter) { chapters.remove(chapter) }
        else if chapter.available(pair) { chapters.insert(chapter) }
    }

    func included() -> [ComparisonChapter] {
        ComparisonChapter.allCases.filter { chapters.contains($0) && $0.available(pair) }
    }

    func usesAxis() -> Bool {
        included().contains { $0 == .events || $0 == .illustrations }
    }

    func heading() -> String {
        title.trimmed().isEmpty ? pair.name() : String(title.trimmed().prefix(120))
    }

    func filename() -> String {
        let cleaned = heading().components(separatedBy: CharacterSet(charactersIn: "/:\\").union(.controlCharacters))
            .joined(separator: " ").searchWords().joined(separator: " ")
        return "Afterlot – " + String(cleaned.prefix(48))
    }

    func body() -> String {
        let parts = [heading(), "Afterlot · Site comparison", identity(pair.a), identity(pair.b)]
        return (parts + included().map(chapter)).joined(separator: "\n\n")
    }

    private func identity(_ site: LotSite) -> String {
        [pair.title(for: site), site.place(), "\(site.typeName()) · \(site.status.description()) · \(site.lifespan())"]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func chapter(_ part: ComparisonChapter) -> String {
        let text: String
        switch part {
        case .use: text = operations()
        case .stories: text = narratives()
        case .measures: text = metrics()
        case .events: text = eventHistory()
        case .illustrations: text = imagePairs()
        case .references: text = links()
        case .evidence: text = documentation()
        }
        return part.rawValue.uppercased() + "\n" + text
    }

    private func operations() -> String {
        [pair.openingText(), pair.sharedUse(), pair.closingText(), pair.durationReading()].joined(separator: "\n")
    }

    private func narratives() -> String {
        [pair.a, pair.b].filter { !$0.story.isEmpty }.map { "\(pair.title(for: $0))\n\($0.story)" }
            .joined(separator: "\n\n")
    }

    private func metrics() -> String {
        let measures = ComparisonMeasure.allCases.filter { !changedOnly || $0.amount(pair.a) != $0.amount(pair.b) }
        guard !measures.isEmpty else { return "All recorded measures match." }
        var rows = measures.map { $0.row(pair) }
        if rows.contains(where: { $0.contains("—") }) { rows.append("A dash indicates missing data.") }
        return rows.joined(separator: "\n")
    }

    private func eventHistory() -> String {
        let groups = ComparisonEvents(bothOnly: alignedOnly).groups(pair, axis: axis)
        guard !groups.isEmpty else { return "No aligned events by \(axis.rawValue.lowercased())." }
        var rows = [axis.explanation()]
        if alignedOnly { rows.append("Only positions with events in both records are listed.") }
        return (rows + groups.map(eventRow)).joined(separator: "\n\n")
    }

    private func eventRow(_ group: ComparisonMomentGroup) -> String {
        if includeDetails { return group.report(axis) }
        let entries = group.moments.map { "\(pair.side(of: $0.site).rawValue) · \($0.event.summary())" }
        return ([axis.caption(group.id)] + entries).joined(separator: "\n")
    }

    private func imagePairs() -> String {
        let gallery = ComparisonGallery(pair: pair, axis: axis, media: .all)
        let matches = gallery.sameDates().compactMap { gallery.closest(to: $0) }
        if !matches.isEmpty {
            let intro = "One pair per matching position.\n" + axis.explanation()
            return ([intro] + matches.map(imageRow)).joined(separator: "\n\n")
        }
        guard let nearest = gallery.closestPair() else { return "No images available for comparison." }
        return "Closest available pair.\n" + axis.explanation() + "\n\n" + imageRow(nearest)
    }

    private func imageRow(_ images: AlignedImages) -> String {
        let mark = axis.mark(images.a.year, for: pair.a)
        return ["A · \(axis.caption(mark))", images.matchText(pair, axis: axis),
                "A · \(images.a.fullCredit())", "B · \(images.b.fullCredit())"].joined(separator: "\n")
    }

    private func links() -> String {
        let links = CitationIndex(pair: pair, grouping: .url, scope: .history)
        return links.sections.map { section in
            let side = section.shared() ? "A + B" : (section.count(for: pair.a) > 0 ? "A" : "B")
            return "\(side) · \(section.title)"
        }.joined(separator: "\n")
    }

    private func documentation() -> String {
        let summary = "Gaps concern this archive only. They do not establish that no other records exist."
        return ([summary] + [pair.a, pair.b].map(documentationForSite)).joined(separator: "\n\n")
    }

    private func documentationForSite(_ site: LotSite) -> String {
        let notes = [eventGap(site), imageGap(site), missingSources(site)].compactMap { $0 }
        return ([pair.title(for: site)] + notes).joined(separator: "\n")
    }

    private func eventGap(_ site: LotSite) -> String {
        let years = Set(site.events.map(\.year)).sorted()
        let intervals = zip(years, years.dropFirst())
        guard let longest = intervals.max(by: { $0.1 - $0.0 < $1.1 - $1.0 }) else {
            return "Fewer than two distinct event years."
        }
        return "Largest gap between events · \(longest.0)–\(longest.1) (\(pair.years(longest.1 - longest.0)))"
    }

    private func imageGap(_ site: LotSite) -> String {
        let years = Set(site.withDrawings().map(\.year))
        let missing = Set(site.events.map(\.year)).subtracting(years).sorted()
        return missing.isEmpty ? "No event years lack images." :
            "Event years without images · " + missing.map(String.init).joined(separator: ", ")
    }

    private func missingSources(_ site: LotSite) -> String? {
        var lines = [String]()
        let unlinked = site.withDrawings().filter { $0.sourceLink() == nil }
        if !unlinked.isEmpty { lines.append("Images without a source link · \(unlinked.count)") }
        if site.sourceLinks().isEmpty { lines.append("No linked history sources.") }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
}

nonisolated struct ComparisonDocument: FileDocument {
    static let readableContentTypes = [UTType.plainText]
    let text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents, let value = String(data: bytes, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = value
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct ComparisonReportEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ComparisonReport
    @State private var exporting = false
    @State private var showPreview = false
    @State private var failure = false
    @State private var saved = false

    init(pair: PairAnalysis) {
        _draft = State(initialValue: ComparisonReport(pair: pair))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s16) {
                    titleField()
                    templates()
                    chapters()
                    options()
                    exportActions()
                    if saved { confirmation() }
                }.insets().padding(.vertical, Gap.s16)
            }
            .lotSurface().navigationTitle("Comparison report")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .scrollDismissesKeyboard(.immediately)
            .navigationDestination(isPresented: $showPreview) { preview() }
            .fileExporter(isPresented: $exporting, document: ComparisonDocument(text: draft.body()),
                          contentType: .plainText, defaultFilename: draft.filename(), onCompletion: finished)
            .alert("Couldn’t save report", isPresented: $failure) {
                Button("OK", role: .cancel) {}
            } message: { Text("Check the destination and available space, then try again.") }
        }.tint(Ink.orange)
    }

    private func titleField() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Title").eyebrow()
            TextField(draft.pair.name(), text: $draft.title, axis: .vertical)
                .lineLimit(1...4).padding(Gap.s14).plate()
                .onChange(of: draft.title) { _, value in
                    if value.count > 120 { draft.title = String(value.prefix(120)) }
                }
            Text("The report includes only the selected site records. Your notes stay private.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func templates() -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Gap.s7) {
                ForEach(ComparisonTemplate.allCases, id: \.self) { template in
                    Button { draft.apply(template) } label: {
                        LotChip(title: template.rawValue, selected: draft.chapters == template.chapters())
                    }.buttonStyle(LotPress())
                }
            }
        }.scrollIndicators(.hidden)
    }

    private func chapters() -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text("Sections").eyebrow()
            ForEach(ComparisonChapter.allCases, id: \.self) { chapter in chapterButton(chapter) }
        }
    }

    private func chapterButton(_ chapter: ComparisonChapter) -> some View {
        let available = chapter.available(draft.pair)
        let included = draft.included().contains(chapter)
        return Button { draft.toggle(chapter) } label: {
            GuideLine(icon: chapter.symbol(), title: chapter.rawValue,
                      detail: available ? nil : "No applicable records",
                      symbol: included ? "checkmark.circle.fill" : "circle",
                      tint: included ? Ink.orange : Ink.muted)
        }.buttonStyle(LotPress()).plate().disabled(!available)
            .accessibilityValue(included ? "Included" : "Excluded")
    }

    @ViewBuilder private func options() -> some View {
        let selected = draft.included()
        if draft.usesAxis() { alignment() }
        if selected.contains(.events) { eventOptions() }
        if selected.contains(.measures) {
            Toggle("Only measures that differ", isOn: $draft.changedOnly).font(ArchiveType.secondary)
        }
    }

    private func alignment() -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Align events and images by").eyebrow()
            StudyModes(options: ComparisonAxis.allCases, selection: $draft.axis) { $0.rawValue }
            Text(draft.axis.explanation()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func eventOptions() -> some View {
        VStack(spacing: Gap.s10) {
            Toggle("Include event descriptions", isOn: $draft.includeDetails)
            Toggle("Only matched events", isOn: $draft.alignedOnly)
        }.font(ArchiveType.secondary)
    }

    private func exportActions() -> some View {
        VStack(spacing: Gap.s9) {
            Button("Preview report", systemImage: "doc.text.magnifyingglass") { showPreview = true }
                .buttonStyle(LotPrimaryStyle())
            HStack {
                saveButton()
                Spacer()
                shareButton()
            }.font(ArchiveType.control).frame(minHeight: Datum.minimumTarget)
        }.disabled(draft.included().isEmpty)
    }

    private func saveButton() -> some View {
        Button("Save text file", systemImage: "folder") {
            saved = false
            exporting = true
        }
    }

    private func shareButton() -> some View {
        ShareLink(item: draft.body(), subject: Text(draft.heading())) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
    }

    private func preview() -> some View {
        ScrollView {
            Text(draft.body()).font(ArchiveType.body).lineSpacing(Gap.s4)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                .padding(Datum.inset)
        }.lotSurface().navigationTitle("Preview")
            .toolbar { ToolbarItem(placement: .primaryAction) { shareButton() } }
    }

    private func finished(_ result: Result<URL, Error>) {
        switch result {
        case .success: saved = true
        case .failure(let error):
            if (error as? CocoaError)?.code != .userCancelled { failure = true }
        }
    }

    private func confirmation() -> some View {
        Label("Report saved", systemImage: "checkmark.circle.fill")
            .font(ArchiveType.control).foregroundStyle(Ink.mint)
    }
}
