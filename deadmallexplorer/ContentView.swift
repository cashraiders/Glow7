import SwiftUI

struct ContentView: View {
    @Environment(LotArchive.self) private var archive
    @Environment(LotDeskStore.self) private var desk
    @Environment(\.researchReduceMotion) private var quiet
    @Environment(LotCoordinator.self) private var navigator
    @AppStorage("lot.introduced") private var introduced = false

    var body: some View {
        ZStack {
            Ink.night.ignoresSafeArea()
            if archive.failed {
                recovery()
            } else if archive.sites.isEmpty {
                Ink.night.ignoresSafeArea()
            } else if !introduced {
                LotTour(complete: finishTour)
            } else {
                LotTabs()
            }
        }.task {
            await archive.load()
            #if DEBUG
            if LotDefaults.testing {
                let args = ProcessInfo.processInfo.arguments
                for flag in ["-studyPlans", "-studyComparison"] {
                    if let i = args.firstIndex(of: flag), i + 1 < args.count, let site = archive.site(args[i + 1]) {
                        if flag == "-studyPlans" { navigator.openPlans(site) }
                        else { navigator.compare(site, .street) }
                    }
                }
            }
            #endif
            await desk.refresh()
        }
            .alert("Research storage", isPresented: Binding(
                get: { ResearchNotice.shared.message != nil },
                set: { if !$0 { ResearchNotice.shared.message = nil } }
            )) {
                Button("OK") { ResearchNotice.shared.message = nil }
            } message: { Text(ResearchNotice.shared.message ?? "") }
            .foregroundStyle(Ink.text)
            .animation(quiet ? nil : Datum.Motion.introduction, value: introduced)
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
                PlantResource.shared.release()
                Task { await LotDecoder.shared.clear() }
            }
    }

    private func finishTour() { introduced = true }
    private func recovery() -> some View {
        VStack {
            LotHint(icon: "archivebox", headline: "Archive unavailable", detail: "The bundled catalog could not be opened.")
            Button("Try again") { Task { await archive.load() } }.buttonStyle(LotPrimaryStyle())
        }.insets()
    }
}

struct LotTabs: View {
    @Environment(LotCoordinator.self) private var coordinator
    @Environment(LotArchive.self) private var archive

    var body: some View {
        @Bindable var navigator = coordinator
        TabView(selection: $navigator.tab) {
            stack(.explore, $navigator.explore) { LotExplore() }
            stack(.saved, $navigator.library) { LotLibrary() }
            stack(.timelines, $navigator.timelines) { ChronicleShelf() }
            stack(.tools, $navigator.tools) { ResearchHome() }
            stack(.settings, $navigator.settings) { LotPreferences() }
        }
        .sheet(item: $navigator.sheet) { item in
            present(item).tint(Ink.orange).foregroundStyle(Ink.text).presentationBackground(Ink.night)
        }
        .fullScreenCover(item: $navigator.viewer) { request in
            LotViewer(request: request).tint(Ink.orange).foregroundStyle(Ink.text)
        }
    }

    private func stack<Screen: View>(_ tab: LotTab, _ path: Binding<NavigationPath>, @ViewBuilder content: () -> Screen) -> some View {
        NavigationStack(path: path) {
            content().navigationDestination(for: LotRoute.self, destination: route)
        }.toolbarBackground(Ink.night, for: .tabBar).toolbarBackground(.visible, for: .tabBar)
            .tabItem { Label(tab.rawValue, systemImage: tab.symbol()) }.tag(tab)
    }

    @ViewBuilder private func route(_ route: LotRoute) -> some View {
        switch route {
        case .record(let id): withSite(id) { LotDossier(site: $0) }
        case .plant(let part): withSite("packard") { PlantStudy(site: $0, part: part) }
        case .studyPlan(let index): withSite("packard") { LotPlans(site: $0, initialZone: index) }
        case .plans(let id): withSite(id) { LotPlans(site: $0) }
        case .gallery(let id): withSite(id) { LotGallery(site: $0) }
        case .index(let id): withSite(id) { LotSources(site: $0) }
        case .notes(let id): withSite(id) { LotNotes(site: $0) }
        case .collection(let id): LotCollection(id: id)
        case .research(let tool): tool.screen()
        case .census(let drill): drill.screen()
        case .preferences(let page): page.screen()
        }
    }

    @ViewBuilder private func withSite<Screen: View>(_ id: String, @ViewBuilder content: (LotSite) -> Screen) -> some View {
        if let site = archive.site(id) { content(site) }
        else { LotHint(icon: "archivebox", headline: "Record removed", detail: "Return to the archive to select another site.") }
    }

    @ViewBuilder private func present(_ item: LotSheet) -> some View {
        switch item {
        case let .chronicle(site, event): ChronicleSeedSheet(site: site, event: event)
        case let .folder(folder, siteID): FolderEditor(folder: folder, adding: siteID)
        case .filing(let site): FolderPicker(site: site)
        case let .memo(site, note, frame): MemoEditor(site: site, note: note, frame: frame)
        case .entry(let site): LotEntryEditor(site: site)
        case .introduction: LotTour { coordinator.sheet = nil }
        }
    }
}
