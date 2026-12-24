import SwiftUI

struct PracticeSession: View {
    @Environment(LotNotebook.self) private var book
    @Environment(\.dismiss) private var dismiss
    @State var round: PracticeRound
    @State private var ending = false
    @State private var failed = false
    @State private var onlyMissed = false

    var body: some View {
        NavigationStack {
            Group {
                if let card = round.current() { turn(card).id(card.id) }
                else { results() }
            }.lotSurface().navigationTitle(title())
                .toolbar { ToolbarItem(placement: .cancellationAction) { leaveButton() } }
                .alert("Leave this round?", isPresented: $ending) {
                    Button("Leave", role: .destructive, action: close)
                    Button("Continue", role: .cancel) {}
                } message: { Text("Progress is saved only for finished rounds.") }
        }.tint(Ink.orange).interactiveDismissDisabled()
    }

    private func title() -> String {
        round.current() == nil ? "Round results" : "Card \(round.index + 1) of \(round.cards.count)"
    }

    private func leaveButton() -> some View {
        Button(round.current() == nil ? "Done" : "End", action: requestExit)
    }

    private func requestExit() {
        if round.current() != nil && !round.responses.isEmpty { ending = true }
        else { close() }
    }

    private func close() { dismiss() }

    private func turn(_ card: PracticeCard) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Gap.s16) {
                    ProgressView(value: Double(round.responses.count), total: Double(round.cards.count))
                    prompt(card)
                    answers(card)
                    if let response = round.latest() {
                        feedback(response).id("practice.feedback")
                    }
                }.insets().padding(.vertical, Gap.s16)
            }.safeAreaInset(edge: .bottom) { footer() }
                .onChange(of: round.responses.count) { _, _ in
                    reader.scrollTo("practice.feedback", anchor: .bottom)
                }
        }
    }

    private func prompt(_ card: PracticeCard) -> some View {
        VStack(alignment: .leading, spacing: Gap.s10) {
            Label(card.topic.rawValue, systemImage: card.topic.symbol()).eyebrow(tint: Ink.orange)
            Text(card.name).font(ArchiveType.headline).foregroundStyle(Ink.muted)
            if let shot = card.photo { imageClue(shot) }
            Text(card.question).font(Datum.heading).accessibilityAddTraits(.isHeader)
        }
    }

    private func imageClue(_ shot: LotPhoto) -> some View {
        VStack(alignment: .leading, spacing: Gap.s5) {
            LotImage(file: shot.file, fit: true).frame(height: 210)
                .plate(Ink.shade).clipShape(.rect(cornerRadius: Datum.radius))
                .accessibilityHidden(false).accessibilityLabel(shot.caption)
            Text(shot.chronicleCredit()).font(ArchiveType.caption).foregroundStyle(Ink.muted)
        }
    }

    private func answers(_ card: PracticeCard) -> some View {
        VStack(spacing: Gap.s9) {
            ForEach(round.choices, id: \.self) { choice in
                answerButton(choice, card: card)
            }
        }.disabled(round.latest() != nil)
    }

    private func answerButton(_ choice: String, card: PracticeCard) -> some View {
        let response = round.latest()
        let picked = response?.choice == choice
        let correct = response != nil && choice == card.answer
        let tint = correct ? Ink.mint : picked ? Ink.red : Ink.text
        return Button { round.answer(choice) } label: {
            HStack(spacing: Datum.gutter) {
                Image(systemName: correct ? "checkmark.circle.fill" : picked ? "xmark.circle.fill" : "circle")
                Text(choice).font(ArchiveType.headline)
                Spacer()
            }.foregroundStyle(tint).multilineTextAlignment(.leading).padding(Gap.s15)
                .plate(correct || picked ? tint.opacity(0.13) : Ink.panel)
        }.buttonStyle(LotPress()).accessibilityLabel(choice).accessibilityAddTraits(picked ? .isSelected : [])
            .accessibilityIdentifier("practice.answer")
    }

    private func feedback(_ response: PracticeResponse) -> some View {
        VStack(alignment: .leading, spacing: Gap.s8) {
            Text(response.feedback()).eyebrow(tint: response.correct() ? Ink.mint : Ink.sun)
            Text(response.card.answer).font(ArchiveType.panelTitle)
            Text(response.card.explanation).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(Gap.s16).plate()
            .accessibilityElement(children: .combine)
    }

    private func footer() -> some View {
        Group {
            if round.latest() == nil {
                Button("Skip this card") { round.answer(nil) }
                    .frame(maxWidth: .infinity, minHeight: Datum.buttonHeight)
            } else {
                Button(round.index + 1 == round.cards.count ? "See results" : "Next card", action: advance)
                    .buttonStyle(LotPrimaryStyle()).accessibilityIdentifier("practice.next")
            }
        }.insets().padding(.vertical, Gap.s9).background(Ink.night)
    }

    private func advance() {
        guard round.latest() != nil else { return }
        round.advance()
        if round.current() == nil { save() }
    }

    private func save() { failed = !book.finishPractice(round) }

    private func results() -> some View {
        let missed = round.missed()
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: Gap.s18) {
                scoreboard()
                if failed { saveError() }
                if !missed.isEmpty { reviewTools(missed) }
                reviewHeading(missed.count)
                ForEach(round.responses) { response in
                    if !onlyMissed || !response.correct() { reviewRow(response) }
                }
            }.insets().padding(.vertical, Gap.s16)
        }
    }

    private func scoreboard() -> some View {
        VStack(spacing: Gap.s8) {
            Text("Correct answers").eyebrow()
            Text(round.score()).font(ArchiveType.clockYear).foregroundStyle(Ink.mint)
                .accessibilityIdentifier("practice.score")
            Text("Best streak · \(round.longestStreak())").font(ArchiveType.numericBody)
            if !failed { Label("Progress saved", systemImage: "checkmark").font(ArchiveType.detail).foregroundStyle(Ink.muted) }
        }.frame(maxWidth: .infinity).padding(.vertical, Gap.s22).plate()
    }

    private func saveError() -> some View {
        Button(action: save) {
            GuideLine(icon: "exclamationmark.triangle", title: "Progress couldn’t be saved", detail: "Tap to retry.",
                      symbol: "arrow.clockwise", tint: Ink.red)
        }.buttonStyle(LotPress()).plate()
    }

    private func reviewTools(_ missed: [PracticeCard]) -> some View {
        VStack(spacing: Gap.s9) {
            Button("Retry missed cards (\(missed.count))") { retry(missed) }
                .buttonStyle(LotPrimaryStyle()).disabled(failed)
            ShareLink(item: round.readingList()) {
                Label("Share review list", systemImage: "square.and.arrow.up")
                    .frame(minHeight: Datum.minimumTarget)
            }
        }
    }

    private func retry(_ missed: [PracticeCard]) {
        onlyMissed = false
        round = PracticeRound(missed.shuffled())
    }

    private func reviewHeading(_ misses: Int) -> some View {
        HStack {
            Text("Review").font(Datum.heading)
            Spacer()
            if misses > 0 && misses < round.cards.count {
                Toggle("Missed only", isOn: $onlyMissed).fixedSize().font(ArchiveType.detail)
            }
        }
    }

    private func reviewRow(_ response: PracticeResponse) -> some View {
        DisclosureGroup {
            Text(response.card.explanation).font(ArchiveType.secondary).foregroundStyle(Ink.muted)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, Gap.s8)
        } label: {
            VStack(alignment: .leading, spacing: Gap.s5) {
                Text(response.card.name).font(ArchiveType.detail).foregroundStyle(Ink.muted)
                Text(response.card.question).font(ArchiveType.headline)
                Text(response.review()).foregroundStyle(response.correct() ? Ink.mint : Ink.sun)
            }
        }.padding(Gap.s15).plate()
    }
}
