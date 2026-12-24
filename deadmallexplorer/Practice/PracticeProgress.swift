import Foundation

struct PracticeMark: Codable, Equatable {
    var attempts = 0
    var hits = 0
    var streak = 0
    var nextReview: Date

    mutating func record(correct: Bool, at date: Date, calendar: Calendar) {
        attempts += 1
        if correct { hits += 1 }
        streak = correct ? streak + 1 : 0
        let days = [0, 1, 3, 7, 14, 30][min(streak, 5)]
        nextReview = calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    func due(at date: Date) -> Bool { nextReview <= date }
}

struct PracticeProgress: Codable, Equatable {
    private(set) var marks: [String: PracticeMark] = [:]

    mutating func record(_ round: PracticeRound, at date: Date, calendar: Calendar = .current) {
        for entry in round.responses {
            let id = entry.card.id
            marks[id, default: PracticeMark(nextReview: date)].record(correct: entry.correct(), at: date, calendar: calendar)
        }
    }

    mutating func removeSite(_ id: String) {
        marks = marks.filter { !$0.key.hasPrefix("\(id)/") }
    }

    mutating func removePhotos(_ files: Set<String>) {
        guard !files.isEmpty else { return }
        marks = marks.filter { id, _ in !files.contains { id.contains("/photo-\($0)-") } }
    }

    func summary(_ cards: [PracticeCard], at date: Date) -> PracticeSummary {
        let scores = cards.compactMap { marks[$0.id] }
        return PracticeSummary(total: cards.count, scores: scores, asOf: date)
    }
}

struct PracticeSummary {
    let total: Int
    let scores: [PracticeMark]
    let asOf: Date

    func accuracy() -> String {
        let attempts = scores.reduce(0) { $0 + $1.attempts }
        guard attempts > 0 else { return "—" }
        let hits = scores.reduce(0) { $0 + $1.hits }
        return (Double(hits) / Double(attempts)).formatted(.percent.precision(.fractionLength(0)))
    }

    func seenRatio() -> Double {
        total == 0 ? 0 : Double(scores.count) / Double(total)
    }

    func dueCount() -> Int {
        scores.lazy.filter { $0.due(at: asOf) }.count
    }

    func nextDate() -> Date? {
        scores.lazy.map(\.nextReview).filter { $0 > asOf }.min()
    }

    func mastery() -> Int {
        scores.lazy.filter { $0.streak >= 3 }.count
    }
}

enum PracticeMode: String, CaseIterable {
    case mixed = "Mixed", fresh = "New", due = "Due", mistakes = "Missed"

    func includes(_ mark: PracticeMark?, at date: Date) -> Bool {
        switch self {
        case .mixed: true
        case .fresh: mark == nil
        case .due: mark?.due(at: date) == true
        case .mistakes: mark?.streak == 0
        }
    }

    func hint() -> String {
        switch self {
        case .mixed: "A shuffled mix of new and familiar cards."
        case .fresh: "Only cards you haven’t answered yet."
        case .due: "Review missed cards now. Correct answers return after 1, 3, 7, 14 and then 30 days."
        case .mistakes: "Repeat cards you missed or skipped on your last attempt."
        }
    }
}

struct PracticeSettings {
    var topics = Set(PracticeTopic.allCases)
    var mode: PracticeMode = .mixed
    var count = 10

    func eligible(_ cards: [PracticeCard], progress: PracticeProgress, date: Date) -> [PracticeCard] {
        cards.filter { topics.contains($0.topic) && mode.includes(progress.marks[$0.id], at: date) }
    }

    /// Interleave topics so a large event archive cannot crowd out place cards.
    func draw(_ eligible: [PracticeCard]) -> [PracticeCard] {
        var pools = Dictionary(grouping: eligible.shuffled(), by: \.topic)
        var picked = [PracticeCard]()
        while picked.count < min(count, eligible.count) {
            for topic in pools.keys.shuffled() where picked.count < count {
                if let card = pools[topic]?.popLast() { picked.append(card) }
                if pools[topic]?.isEmpty == true { pools.removeValue(forKey: topic) }
            }
        }
        return picked
    }

    mutating func toggle(_ topic: PracticeTopic) {
        if topics.contains(topic) { topics.remove(topic) }
        else { topics.insert(topic) }
    }
}

struct PracticeResponse: Identifiable {
    let card: PracticeCard
    let choice: String?
    var id: String { card.id }

    func correct() -> Bool { choice == card.answer }

    func feedback() -> String {
        if choice == nil { return "Skipped" }
        return correct() ? "Correct" : "Try again later"
    }

    func review() -> String {
        if correct() { return card.answer }
        return "\(choice ?? "Skipped") → \(card.answer)"
    }
}

struct PracticeRound {
    let cards: [PracticeCard]
    private(set) var index = 0
    private(set) var choices: [String]
    private(set) var responses: [PracticeResponse] = []

    init(_ cards: [PracticeCard]) {
        self.cards = cards
        choices = cards.first?.choices() ?? []
    }

    func current() -> PracticeCard? {
        cards.indices.contains(index) ? cards[index] : nil
    }

    func latest() -> PracticeResponse? {
        responses.indices.contains(index) ? responses[index] : nil
    }

    mutating func answer(_ choice: String?) {
        guard let card = current(), latest() == nil else { return }
        if let choice, !choices.contains(choice) { return }
        responses.append(PracticeResponse(card: card, choice: choice))
    }

    mutating func advance() {
        guard latest() != nil else { return }
        index += 1
        choices = current()?.choices() ?? []
    }

    func score() -> String {
        let hits = responses.filter { $0.correct() }.count
        return "\(hits) / \(responses.count)"
    }

    func missed() -> [PracticeCard] {
        responses.filter { !$0.correct() }.map(\.card)
    }

    func longestStreak() -> Int {
        var best = 0, current = 0
        for response in responses {
            current = response.correct() ? current + 1 : 0
            best = max(best, current)
        }
        return best
    }

    func readingList() -> String {
        let sections = responses.filter { !$0.correct() }.map { $0.card.reference() }
        return (["Afterlot · Review list"] + sections).joined(separator: "\n\n")
    }
}
