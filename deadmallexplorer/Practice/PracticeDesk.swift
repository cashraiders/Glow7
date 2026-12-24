import SwiftUI

struct PracticeDesk: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotNotebook.self) private var book
    @State private var selection = ResearchSelection.archive
    @State private var settings = PracticeSettings()
    @State private var round: PracticeRound?
    @State private var showingProgress = false
    @State private var now = Date()
    @Environment(\.scenePhase) private var scene

    var body: some View {
        let sites = selection.sites(archive, book)
        let deck = PracticeDeck(archive: archive.sites)
        let cards = deck.cards(for: sites)
        let available = settings.eligible(cards, progress: book.practice, date: now)
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.s18) {
                overview(book.practice.summary(cards, at: now))
                ResearchSelectionMenu(selection: $selection)
                modePicker()
                topicPicker(cards)
                if available.isEmpty { empty(cards) }
                else { lengthPicker(available.count) }
            }.insets().padding(.vertical, Gap.s16)
        }.lotSurface().navigationTitle("Study cards")
            .safeAreaInset(edge: .bottom) { startButton(available) }
            .sheet(isPresented: $showingProgress, onDismiss: refresh) {
                PracticeReport(cards: cards)
            }
            .fullScreenCover(isPresented: presentingRound(), onDismiss: refresh) {
                if let round { PracticeSession(round: round) }
            }
            .onAppear(perform: refresh)
            .onChange(of: scene) { _, phase in if phase == .active { refresh() } }
    }

    private func overview(_ summary: PracticeSummary) -> some View {
        Button(action: showProgress) {
            VStack(alignment: .leading, spacing: Gap.s10) {
                HStack {
                    Text("Practice progress").font(ArchiveType.headline)
                    Spacer()
                    Image(systemName: "chart.bar").foregroundStyle(Ink.orange)
                }
                ProgressView(value: summary.seenRatio()).tint(Ink.mint)
                HStack {
                    Text("\(summary.scores.count) of \(summary.total) seen")
                    Spacer()
                    Text("\(summary.dueCount()) due")
                }.font(ArchiveType.numericDetail).foregroundStyle(Ink.muted)
            }.padding(Gap.s16).plate()
        }.buttonStyle(LotPress()).accessibilityIdentifier("practice.progress")
    }

    private func modePicker() -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Round").eyebrow()
            Picker("Round", selection: $settings.mode) {
                ForEach(PracticeMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Text(settings.mode.hint()).font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }
    }

    private func topicPicker(_ cards: [PracticeCard]) -> some View {
        let groups = Dictionary(grouping: cards, by: \.topic)
        return VStack(alignment: .leading, spacing: Gap.s8) {
            HStack {
                Text("Topics").eyebrow()
                Spacer()
                Button("All", action: selectAll).font(ArchiveType.control).padding(.vertical, Gap.s8)
            }
            VStack(spacing: 0) {
                ForEach(PracticeTopic.allCases) { topic in
                    topicButton(topic, count: groups[topic]?.count ?? 0)
                }
            }.plate().buttonStyle(LotPress())
        }
    }

    private func topicButton(_ topic: PracticeTopic, count: Int) -> some View {
        let on = settings.topics.contains(topic)
        return Button { settings.toggle(topic) } label: {
            GuideLine(icon: topic.symbol(), title: "\(topic.rawValue) · \(count)", detail: topic.guide(),
                      symbol: on ? "checkmark.circle.fill" : "circle", tint: on ? Ink.orange : Ink.muted)
        }.accessibilityAddTraits(on ? .isSelected : []).disabled(count == 0).opacity(count == 0 ? 0.5 : 1)
    }

    private func lengthPicker(_ available: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.s9) {
            Text("Round length").eyebrow()
            Picker("Round length", selection: $settings.count) {
                ForEach([5, 10, 15, 20], id: \.self) { Text(String($0)).tag($0) }
            }.pickerStyle(.segmented)
            if available < settings.count {
                Text("This selection has \(available) available. Each card appears once.")
                    .font(ArchiveType.detail).foregroundStyle(Ink.muted)
            }
        }
    }

    private func empty(_ cards: [PracticeCard]) -> some View {
        VStack {
            LotHint(icon: "square.stack", headline: "No cards in this round",
                    detail: cards.isEmpty ? "Choose another site or collection." : "Try a different mode or include more topics.")
            Button("Reset selection", action: reset)
        }
    }

    private func startButton(_ available: [PracticeCard]) -> some View {
        let count = min(settings.count, available.count)
        return Button(count == 1 ? "Study 1 card" : "Study \(count) cards") {
            round = PracticeRound(settings.draw(available))
        }.buttonStyle(LotPrimaryStyle()).disabled(available.isEmpty).accessibilityIdentifier("practice.start")
            .insets().padding(.vertical, Gap.s10).background(Ink.night)
    }

    private func presentingRound() -> Binding<Bool> {
        Binding(get: { round != nil }, set: { if !$0 { round = nil } })
    }

    private func refresh() { now = Date() }
    private func showProgress() { showingProgress = true }
    private func selectAll() { settings.topics = Set(PracticeTopic.allCases) }
    private func reset() {
        selection = .archive
        settings = PracticeSettings()
        refresh()
    }
}

private struct PracticeReport: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    let cards: [PracticeCard]

    var body: some View {
        let now = Date()
        let summary = book.practice.summary(cards, at: now)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s18) {
                    summaryPanel(summary)
                    topicList(now)
                    schedule(summary)
                    Button("Clear all study progress", role: .destructive, action: confirm)
                        .frame(maxWidth: .infinity, minHeight: Datum.minimumTarget)
                        .disabled(book.practice.marks.isEmpty)
                }.insets().padding(.vertical, Gap.s18)
            }.lotSurface().navigationTitle("Practice progress")
                .toolbar { Button("Done") { dismiss() } }
                .alert("Clear progress for every site?", isPresented: $confirming) {
                    Button("Clear", role: .destructive, action: book.clearPractice)
                    Button("Cancel", role: .cancel) {}
                } message: { Text("All practice scores and review dates will be erased. Your archive stays intact.") }
        }
    }

    private func summaryPanel(_ summary: PracticeSummary) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Text("Selected sites").eyebrow()
            HStack {
                metric("Accuracy", summary.accuracy())
                metric("Due", String(summary.dueCount()))
                metric("Mastered", String(summary.mastery()))
            }
            Text("Three correct answers in a row mark a card as mastered. Skipped cards count as misses.")
                .font(ArchiveType.detail).foregroundStyle(Ink.muted)
        }.padding(Gap.s16).plate()
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack {
            Text(value).font(ArchiveType.numericStat).foregroundStyle(Ink.mint)
            Text(label).font(ArchiveType.caption)
        }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }

    private func topicList(_ date: Date) -> some View {
        let grouped = Dictionary(grouping: cards, by: \.topic)
        return VStack(alignment: .leading, spacing: Gap.s16) {
            Text("Coverage by topic").font(Datum.heading)
            ForEach(PracticeTopic.allCases) { topic in
                if let pool = grouped[topic] {
                    topicScore(topic, book.practice.summary(pool, at: date))
                }
            }
        }
    }

    private func topicScore(_ topic: PracticeTopic, _ summary: PracticeSummary) -> some View {
        VStack(spacing: Gap.s8) {
            HStack {
                Label(topic.rawValue, systemImage: topic.symbol())
                Spacer()
                Text("\(summary.scores.count) / \(summary.total)").font(Datum.label)
            }
            ProgressView(value: summary.seenRatio()).tint(Ink.orange)
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func schedule(_ summary: PracticeSummary) -> some View {
        if let date = summary.nextDate() {
            GuideLine(icon: "calendar", title: "Next scheduled review",
                      detail: date.formatted(date: .abbreviated, time: .shortened), symbol: "").plate()
        }
    }

    private func confirm() { confirming = true }
}
