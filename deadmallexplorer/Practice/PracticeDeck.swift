import Foundation

enum PracticeTopic: String, CaseIterable, Identifiable {
    case years = "Dates", location = "Places", history = "Events", image = "Photographs", status = "Status"
    var id: String { rawValue }

    func symbol() -> String {
        switch self {
        case .years: "calendar"
        case .location: "mappin.and.ellipse"
        case .history: "clock.arrow.circlepath"
        case .image: "photo"
        case .status: "building.2"
        }
    }

    func guide() -> String {
        switch self {
        case .years: "Opening, closure and years in use"
        case .location: "Match sites to their cities"
        case .history: "Date an event or put two in order"
        case .image: "Date a view using visual clues"
        case .status: "Recall the status in the archive"
        }
    }
}

struct PracticeCard: Identifiable {
    let id: String
    let siteID: String
    let name: String
    let topic: PracticeTopic
    let question: String
    let answer: String
    let alternatives: [String]
    let explanation: String
    var photo: LotPhoto?

    func choices() -> [String] {
        ([answer] + alternatives.shuffled().prefix(3)).shuffled()
    }

    func accepts(_ choice: String) -> Bool {
        choice == answer || alternatives.contains(choice)
    }

    func reference() -> String {
        [name, question, answer, explanation, photo?.chronicleCredit() ?? ""]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Generate distractors from the full catalogue even when studying just one
/// site. Select cards only from the user's scope. No remote content is needed.
struct PracticeDeck {
    private let places: [String]
    private let dates: [Int]
    private let spans: [Int]
    private let repeatedNames: Set<String>

    init(archive: [LotSite]) {
        places = Set(archive.map { $0.place() }).sorted()
        let byName = Dictionary(grouping: archive, by: { $0.name.lowercased() })
        repeatedNames = Set(byName.filter { $0.value.count > 1 }.keys)
        let bounds = archive.flatMap { [$0.opened, $0.closed] }
        let history = archive.flatMap { $0.events.map(\.year) }
        let shots = archive.flatMap { $0.photos.map(\.year) }
        dates = Set(bounds + history + shots).sorted()
        spans = Set(archive.map { $0.span() }).sorted()
    }

    func cards(for sites: [LotSite]) -> [PracticeCard] {
        var seen = Set<String>()
        return sites.flatMap { cards(at: $0) }.filter { seen.insert($0.id).inserted }
    }

    private func cards(at site: LotSite) -> [PracticeCard] {
        var result = periodCards(site)
        if let location = locationCard(site) { result.append(location) }
        if let status = statusCard(site) { result.append(status) }
        result += historyCards(site)
        result += site.photos.compactMap { photoCard(site, $0) }
        return result
    }

    private func card(_ site: LotSite, key: String, topic: PracticeTopic, question: String,
                      answer: String, options: [String], explanation: String, photo: LotPhoto? = nil) -> PracticeCard? {
        var known = Set([answer.lowercased()])
        let alternatives = options.filter { !$0.trimmed().isEmpty && known.insert($0.lowercased()).inserted }
        guard !alternatives.isEmpty, !answer.trimmed().isEmpty else { return nil }
        return PracticeCard(id: "\(site.id)/\(key)", siteID: site.id, name: displayName(site),
                            topic: topic, question: question, answer: answer,
                            alternatives: alternatives, explanation: explanation, photo: photo)
    }

    private func displayName(_ site: LotSite) -> String {
        if repeatedNames.contains(site.name.lowercased()) { return "\(site.name) · \(site.place())" }
        return site.name
    }

    private func neighbors(_ value: Int, in pool: [Int]) -> [String] {
        // Only the eight closest candidates on either side can make the cut.
        var low = 0, high = pool.count
        while low < high {
            let middle = (low + high) / 2
            if pool[middle] < value { low = middle + 1 } else { high = middle }
        }
        return pool[max(0, low - 8)..<min(pool.count, low + 9)]
            .filter { $0 != value }.sorted { abs($0 - value) < abs($1 - value) }
            .prefix(8).map(String.init)
    }

    private func periodCards(_ site: LotSite) -> [PracticeCard] {
        let detail = "The original use spans \(site.lifespan()), a difference of \(site.span()) years."
        return [
            card(site, key: "opened-\(site.opened)", topic: .years, question: "When did this site open?",
                 answer: String(site.opened), options: neighbors(site.opened, in: dates), explanation: detail),
            card(site, key: "closed-\(site.closed)", topic: .years, question: "When did its original use end?",
                 answer: String(site.closed), options: neighbors(site.closed, in: dates), explanation: detail),
            card(site, key: "span-\(site.span())", topic: .years, question: "How many years separate opening and closure?",
                 answer: String(site.span()), options: neighbors(site.span(), in: spans), explanation: detail)
        ].compactMap { $0 }
    }

    private func locationCard(_ site: LotSite) -> PracticeCard? {
        // A disambiguating place label would expose the correct answer.
        guard !repeatedNames.contains(site.name.lowercased()) else { return nil }
        return card(site, key: "place", topic: .location, question: "Where is this site?",
                    answer: site.place(), options: places, explanation: "\(site.typeName()) · \(site.place())")
    }

    private func statusCard(_ site: LotSite) -> PracticeCard? {
        card(site, key: "status-\(site.status.rawValue)", topic: .status,
             question: "Which status does the archive list?",
             answer: site.status.description(), options: LotStatus.allCases.map { $0.description() },
             explanation: site.story)
    }

    private func historyCards(_ site: LotSite) -> [PracticeCard] {
        let titles = Dictionary(grouping: site.events, by: { $0.title.lowercased() })
        let events = site.events.filter { titles[$0.title.lowercased()]?.count == 1 }.sorted { $0.year < $1.year }
        var result = events.enumerated().compactMap { index, event in
            card(site, key: "date-\(index)-\(event.year)", topic: .history,
                 question: "In what year did “\(event.title)” happen?",
                 answer: String(event.year), options: neighbors(event.year, in: dates), explanation: event.detail)
        }
        for (index, pair) in zip(events, events.dropFirst()).enumerated() where pair.0.year < pair.1.year {
            if let order = sequenceCard(site, index: index, first: pair.0, second: pair.1) { result.append(order) }
        }
        return result
    }

    private func sequenceCard(_ site: LotSite, index: Int, first: LotEvent, second: LotEvent) -> PracticeCard? {
        card(site, key: "order-\(index)-\(first.year)-\(second.year)", topic: .history,
             question: "Which event came first?", answer: first.title, options: [second.title],
             explanation: "\(first.summary())\n\(second.summary())")
    }

    private func photoCard(_ site: LotSite, _ photo: LotPhoto) -> PracticeCard? {
        guard photo.year > 0 else { return nil }
        return card(site, key: "photo-\(photo.file)-\(photo.year)", topic: .image,
                    question: "What year does this view show?", answer: photo.yearLabel(),
                    options: neighbors(photo.year, in: dates), explanation: photo.caption, photo: photo)
    }
}
