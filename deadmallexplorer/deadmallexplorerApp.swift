import SwiftUI

@main
struct AfterlotApp: App {
    @UIApplicationDelegateAdaptor(MarqueeAppLifecycleAnchor.self) var appDelegate
    @State private var archive = LotArchive()
    @State private var notebook = LotNotebook()
    @State private var navigator = LotCoordinator()
    @State private var ledger = ChronicleLedger(defaults: LotDefaults.store)
    @State private var desk = LotDeskStore(defaults: LotDefaults.store)
    @Environment(\.accessibilityReduceMotion) private var systemMotion
    @AppStorage("lot.reduceMotion", store: LotDefaults.store) private var reduceMotion = false
    private let externalAccess = ExternalAccess()

    var body: some Scene {
        WindowGroup {
            MarqueePortalShell(loader: LotLaunch()) {
                ContentView()
            }
            .environment(archive).environment(notebook)
            .environment(navigator).environment(ledger)
            .environment(desk)
            .environment(\.externalAccess, externalAccess)
            .defaultAppStorage(LotDefaults.store)
            .environment(\.researchReduceMotion, systemMotion || reduceMotion)
            .transaction { if systemMotion || reduceMotion { $0.disablesAnimations = true } }
            .preferredColorScheme(.dark)
            .tint(Ink.orange)
            .task {
                await archive.load()
                await desk.refresh()
            }
        }
    }
}
