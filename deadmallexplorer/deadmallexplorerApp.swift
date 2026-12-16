import SwiftUI

@main
struct AfterlotApp: App {
    @UIApplicationDelegateAdaptor(VesperAppLifecycleAnchor.self) var appDelegate
    @State private var archive = LotArchive()
    @State private var notebook = LotNotebook()
    @State private var navigator = LotCoordinator()
    @State private var ledger = ChronicleLedger()
    private let externalAccess = ExternalAccess()

    var body: some Scene {
        WindowGroup {
            VesperPortalShell(loader: LotLaunch()) {
                ContentView()
                    .environment(archive).environment(notebook)
                    .environment(navigator).environment(ledger)
                    .environment(\.externalAccess, externalAccess)
                    .preferredColorScheme(.dark)
                    .tint(Ink.orange)
            }
        }
    }
}
