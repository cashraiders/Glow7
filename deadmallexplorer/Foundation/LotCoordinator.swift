import SwiftUI

enum LotTab: String, Hashable, CaseIterable {
    case explore = "Explore", saved = "Library", timelines = "Timelines", tools = "Tools", settings = "Settings"
    func symbol() -> String {
        switch self {
        case .explore: "square.grid.2x2"
        case .saved: "bookmark"
        case .timelines: "point.3.connected.trianglepath.dotted"
        case .tools: "scope"
        case .settings: "gearshape"
        }
    }
}

enum LotRoute: Hashable {
    case record(String)
    case plans(String)
    case plant(PlantPart?)
    case studyPlan(Int?)
    case gallery(String)
    case index(String)
    case notes(String)
    case collection(UUID)
    case research(ResearchTool)
    case census(CensusDrill)
    case preferences(GuidePage)
}

struct LightRequest: Identifiable {
    let id = UUID()
    let site: LotSite
    let layer: LotLayer
    var photo: LotPhoto?
    var compare = false
}

enum LotSheet: Identifiable {
    case chronicle(LotSite, LotEvent?)
    case folder(LotFolder?, String?)
    case filing(LotSite)
    case memo(LotSite, LotMemo?, String?)
    case entry(LotSite?)
    case introduction
    var id: String {
        switch self {
        case .chronicle: "chronicle"
        case .folder: "folder"
        case .filing: "filing"
        case .memo: "memo"
        case .entry: "entry"
        case .introduction: "tour"
        }
    }
}

@Observable final class LotCoordinator {
    var tab = LotTab.explore
    var explore = NavigationPath()
    var library = NavigationPath()
    var timelines = NavigationPath()
    var tools = NavigationPath()
    var settings = NavigationPath()
    var sheet: LotSheet?
    var viewer: LightRequest?
    var libraryPage = LibraryPage.bookmarks

    func select(_ tab: LotTab) { self.tab = tab }
    func go(_ route: LotRoute) {
        switch tab {
        case .explore: explore.append(route)
        case .saved: library.append(route)
        case .timelines: timelines.append(route)
        case .tools: tools.append(route)
        case .settings: settings.append(route)
        }
    }

    func open(_ site: LotSite) { go(.record(site.id)) }
    func openPlans(_ site: LotSite) { go(.plans(site.id)) }
    func openGallery(_ site: LotSite) { go(.gallery(site.id)) }
    func openIndex(_ site: LotSite) { go(.index(site.id)) }
    func openNotes(_ site: LotSite) { go(.notes(site.id)) }
    func openFolder(_ folder: LotFolder) { go(.collection(folder.id)) }
    func show(_ page: GuidePage) { go(.preferences(page)) }
    func editFolder(_ item: LotFolder? = nil, adding site: String? = nil) { sheet = .folder(item, site) }
    func file(_ site: LotSite) { sheet = .filing(site) }
    func annotate(_ site: LotSite, note: LotMemo? = nil, frame: String? = nil) { sheet = .memo(site, note, frame) }
    func edit(_ site: LotSite? = nil) { sheet = .entry(site) }
    func build(_ site: LotSite, event: LotEvent? = nil) { sheet = .chronicle(site, event) }
    func tour() { sheet = .introduction }
    func view(_ site: LotSite, _ layer: LotLayer, _ photo: LotPhoto) {
        viewer = LightRequest(site: site, layer: layer, photo: photo)
    }
    func compare(_ site: LotSite, _ layer: LotLayer) {
        viewer = LightRequest(site: site, layer: layer, compare: true)
    }
    func showLibrary(_ page: LibraryPage) {
        library = NavigationPath()
        libraryPage = page
        select(.saved)
    }
    func showTimelines() {
        timelines = NavigationPath()
        select(.timelines)
    }
    func browse() {
        explore = NavigationPath()
        select(.explore)
    }
    func clearHistory() {
        explore = NavigationPath()
        library = NavigationPath()
        timelines = NavigationPath()
        tools = NavigationPath()
        libraryPage = .bookmarks
    }
}
