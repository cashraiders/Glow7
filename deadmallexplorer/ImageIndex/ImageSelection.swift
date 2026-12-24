import SwiftUI

/// The order of selection is also the order of the numbered references. Never retain a copy
/// of the original photo or caption here. Removing a local record must remove it from export.
struct ImageSelection {
    private(set) var order: [String] = []

    func entries(in catalog: ImageCatalog) -> [IndexedPhoto] {
        let lookup = Dictionary(catalog.images.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { lookup[$0] }
    }

    func position(_ item: IndexedPhoto) -> Int? { order.firstIndex(of: item.id).map { $0 + 1 } }

    func selectedCount(in images: [IndexedPhoto]) -> Int {
        let ids = Set(order)
        return images.lazy.filter { ids.contains($0.id) }.count
    }

    mutating func toggle(_ item: IndexedPhoto) {
        if let index = order.firstIndex(of: item.id) { order.remove(at: index) }
        else { order.append(item.id) }
    }

    mutating func include(_ items: [IndexedPhoto]) {
        var seen = Set(order)
        for item in items where seen.insert(item.id).inserted { order.append(item.id) }
    }

    mutating func exclude(_ items: [IndexedPhoto]) {
        let removing = Set(items.map(\.id))
        order.removeAll(where: removing.contains)
    }

    mutating func invert(_ items: [IndexedPhoto]) {
        let original = Set(order)
        exclude(items)
        include(items.filter { !original.contains($0.id) })
    }

    mutating func prune(keeping ids: Set<String>) {
        order.removeAll { !ids.contains($0) }
    }

    mutating func move(from offsets: IndexSet, to target: Int) {
        guard offsets.allSatisfy(order.indices.contains), (0...order.count).contains(target) else { return }
        order.move(fromOffsets: offsets, toOffset: target)
    }

    mutating func arrange(_ sort: ImageOrder, in catalog: ImageCatalog) {
        order = sort.sorted(entries(in: catalog), audit: catalog.audit).map(\.id)
    }

    mutating func reverse() { order.reverse() }
}

enum ImageLayout: String, CaseIterable, Identifiable {
    case grid = "Grid", list = "Captions", grouped = "By group", checks = "Checks"
    var id: String { rawValue }

    func icon() -> String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        case .grouped: "chart.bar"
        case .checks: "checklist"
        }
    }
}

enum ImagePanel: String, Identifiable {
    case refine, sheet, help
    var id: String { rawValue }
}

@Observable final class ImageIndexModel {
    var filter = ImageFilter()
    var order: ImageOrder = .newest
    var layout = ImageLayout.grid
    var group = ImageFacet.creator
    var selection = ImageSelection()
    var selecting = false
    var panel: ImagePanel?

    func results(_ catalog: ImageCatalog) -> [IndexedPhoto] {
        order.sorted(filter.matches(catalog), audit: catalog.audit)
    }

    func apply(_ value: ImageFilter) {
        filter = value
        panel = nil
    }

    func resetSearch() {
        filter = ImageFilter()
        layout = .grid
    }

    func showGroup(_ value: ImageFacetValue) {
        filter.narrow(to: value, for: group)
        layout = .grid
    }

    func showFinding(_ issue: ImageFinding) {
        filter.finding = issue
        layout = .list
    }

    func showSheet() {
        selecting = false
        panel = .sheet
    }

    func select(_ item: IndexedPhoto) {
        selecting = true
        selection.toggle(item)
    }

    func toggleRange(_ items: [IndexedPhoto]) {
        if selection.selectedCount(in: items) == items.count { selection.exclude(items) }
        else { selection.include(items) }
    }

    func clearSelection() {
        selection = ImageSelection()
        selecting = false
    }

    func showResults() {
        layout = .grid
        selecting = true
        panel = nil
    }
}
