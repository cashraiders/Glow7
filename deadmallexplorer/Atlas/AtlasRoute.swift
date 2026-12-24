import Foundation
import Observation

nonisolated struct AtlasLeg: Identifiable {
    let number: Int
    let start: AtlasPin
    let end: AtlasPin
    let measurement: AtlasReading
    let cumulative: Double
    var id: Int { number }

    init(_ number: Int, from start: AtlasPin, to end: AtlasPin, previous: Double) {
        self.number = number
        self.start = start
        self.end = end
        measurement = AtlasReading(end, from: start)
        cumulative = previous + measurement.meters
    }

    func heading() -> String {
        "\(start.site.name) → \(end.site.name)"
    }

    func summary(_ units: AtlasUnits) -> String {
        "\(number). \(heading())\n\(measurement.relativeText(units)) · \(units.label(cumulative)) total"
    }
}

nonisolated struct AtlasItinerary {
    let stops: [AtlasPin]
    let roundTrip: Bool
    let legs: [AtlasLeg]

    init(stops: [AtlasPin], roundTrip: Bool) {
        self.stops = stops
        self.roundTrip = roundTrip && stops.count > 1
        legs = Self.buildLegs(stops, returnToStart: self.roundTrip)
    }

    private static func buildLegs(_ stops: [AtlasPin], returnToStart: Bool) -> [AtlasLeg] {
        guard let first = stops.first else { return [] }
        var result: [AtlasLeg] = []
        var previous = first
        for pin in stops.dropFirst() + (returnToStart ? [first] : []) {
            let leg = AtlasLeg(result.count + 1, from: previous, to: pin, previous: result.last?.cumulative ?? 0)
            result.append(leg)
            previous = pin
        }
        return result
    }

    func total() -> Double { legs.last?.cumulative ?? 0 }

    func mean() -> Double {
        legs.isEmpty ? 0 : total() / Double(legs.count)
    }

    func longest() -> AtlasLeg? {
        legs.max { $0.measurement.meters < $1.measurement.meters }
    }

    func cities() -> [String] {
        var seen = Set<String>()
        return stops.map { $0.cityLabel() }.filter { seen.insert($0).inserted }
    }

    func countLabel() -> String {
        stops.count == 1 ? "1 stop" : "\(stops.count) stops"
    }

    func title() -> String {
        guard let first = stops.first, let last = stops.last else { return "New route" }
        if roundTrip { return "Loop from \(first.cityLabel())" }
        if cities().count == 1 { return "Sites in \(first.cityLabel())" }
        if first.cityLabel() == last.cityLabel() { return "Sites around \(first.cityLabel())" }
        return "\(first.cityLabel()) to \(last.cityLabel())"
    }

    func folder(name: String, id: UUID = UUID()) -> LotFolder {
        LotFolder(id: id, name: name.trimmed(), symbol: "map", ids: stops.map(\.id))
    }

    func suggestedName(used: [String]) -> String {
        let base = String(title().prefix(58))
        var name = base
        var version = 2
        while used.contains(where: { $0.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            name = "\(base) \(version)"
            version += 1
        }
        return name
    }

    func sharesPersonalData() -> Bool { stops.contains { $0.site.owned() } }

    func share(_ units: AtlasUnits) -> String {
        let lines = [title(), "\(countLabel()) · \(units.label(total())) straight-line distance",
                     "Distances and initial bearings are estimates for geographic comparison."]
        let sites = stops.enumerated().map { "\($0.offset + 1). \($0.element.site.name) · \($0.element.cityLabel())" }
        let path = legs.map { $0.summary(units) }
        let legSection = path.isEmpty ? [] : ["", "Legs"] + path
        return (lines + ["", "Stops"] + sites + legSection).joined(separator: "\n")
    }

    /// Greedy nearest-neighbor order, retaining the user's starting point. Only propose improvements.
    func shorterOrder() -> [String]? {
        guard stops.count >= 3, let first = stops.first else { return nil }
        var ordered = [first]
        var remaining = Array(stops.dropFirst())
        while let last = ordered.last, !remaining.isEmpty {
            let nearest = remaining.indices.min { a, b in
                last.point.distance(to: remaining[a].point) < last.point.distance(to: remaining[b].point)
            }
            guard let nearest else { break }
            ordered.append(remaining.remove(at: nearest))
        }
        let candidate = AtlasItinerary(stops: ordered, roundTrip: roundTrip)
        return candidate.total() + 0.01 < total() ? ordered.map(\.id) : nil
    }

    func sort(_ order: AtlasRouteOrder) -> [String]? {
        switch order {
        case .reverse: return stops.reversed().map(\.id)
        case .shorter: return shorterOrder()
        case .westEast: return stops.sorted { $0.site.longitude < $1.site.longitude }.map(\.id)
        case .northSouth: return stops.sorted { $0.site.latitude > $1.site.latitude }.map(\.id)
        case .oldest: return stops.sorted { $0.site.opened < $1.site.opened }.map(\.id)
        }
    }
}

nonisolated enum AtlasRouteOrder: String, CaseIterable, Identifiable {
    case reverse = "Reverse", shorter = "Shorten from first stop", westEast = "West to east"
    case northSouth = "North to south", oldest = "Opening year"
    var id: String { rawValue }

    func symbol() -> String {
        switch self {
        case .reverse: "arrow.up.arrow.down"
        case .shorter: "point.topleft.down.to.point.bottomright.curvepath"
        case .westEast: "arrow.right"
        case .northSouth: "arrow.down"
        case .oldest: "clock"
        }
    }
}

nonisolated struct AtlasPlan: Equatable {
    static let maximum = 64
    private(set) var ids: [String] = []
    var roundTrip = false

    func itinerary(in index: AtlasIndex) -> AtlasItinerary {
        AtlasItinerary(stops: index.ordered(ids), roundTrip: roundTrip)
    }

    func contains(_ id: String) -> Bool { ids.contains(id) }

    func number(_ id: String) -> Int? {
        ids.firstIndex(of: id).map { $0 + 1 }
    }

    func canToggle(_ id: String) -> Bool {
        contains(id) || ids.count < Self.maximum
    }

    mutating func toggle(_ id: String) {
        guard canToggle(id) else { return }
        if contains(id) { ids.removeAll { $0 == id } }
        else { ids.append(id) }
        if ids.count < 2 { roundTrip = false }
    }

    mutating func move(_ id: String, to position: Int) {
        guard ids.indices.contains(position), let from = ids.firstIndex(of: id) else { return }
        ids.insert(ids.remove(at: from), at: position)
    }

    mutating func append(_ additions: [String]) {
        var seen = Set(ids)
        for id in additions where seen.insert(id).inserted {
            guard ids.count < Self.maximum else { return }
            ids.append(id)
        }
    }

    mutating func replace(with ordered: [String]) {
        ids = []
        append(ordered)
        if ids.count < 2 { roundTrip = false }
    }

    mutating func reconcile(_ valid: Set<String>) {
        ids.removeAll { !valid.contains($0) }
        if ids.count < 2 { roundTrip = false }
    }
}

@Observable final class AtlasPlanner {
    private(set) var current = AtlasPlan()
    private var undoStack = [AtlasPlan]()
    private var redoStack = [AtlasPlan]()
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    func edit(_ change: (inout AtlasPlan) -> Void) {
        var next = current
        change(&next)
        guard next != current else { return }
        undoStack.append(current)
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
        current = next
    }

    func undo() {
        guard let prior = undoStack.popLast() else { return }
        redoStack.append(current)
        current = prior
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(current)
        current = next
    }

    func reconcile(_ valid: Set<String>) {
        current.reconcile(valid)
        undoStack = cleaned(undoStack, valid: valid)
        redoStack = cleaned(redoStack, valid: valid)
    }

    private func cleaned(_ history: [AtlasPlan], valid: Set<String>) -> [AtlasPlan] {
        var result = [AtlasPlan]()
        for var plan in history {
            plan.reconcile(valid)
            if plan != result.last { result.append(plan) }
        }
        if result.last == current { result.removeLast() }
        return result
    }

    func toggle(_ id: String) { edit { $0.toggle(id) } }

    func clear() { edit { $0 = AtlasPlan() } }

    func move(_ id: String, to position: Int) {
        edit { $0.move(id, to: position) }
    }

    @discardableResult
    func arrange(_ order: AtlasRouteOrder, in index: AtlasIndex) -> Bool {
        let route = current.itinerary(in: index)
        guard let ids = route.sort(order) else { return false }
        edit { $0.replace(with: ids) }
        return true
    }
}
