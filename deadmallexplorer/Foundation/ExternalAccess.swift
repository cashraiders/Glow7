import Network
import SwiftUI

enum LotGlyphJoin {
    static func utf8(_ parts: [[UInt8]]) -> String {
        String(bytes: parts.flatMap { $0 }, encoding: .utf8) ?? ""
    }
}

final class ExternalAccess {
    private let monitor = NWPathMonitor()

    init() {
        monitor.start(queue: DispatchQueue(label: "Afterlot.ExternalAccess", qos: .utility))
    }

    var offline: Bool { monitor.currentPath.status == .unsatisfied }

    deinit { monitor.cancel() }
}

private struct ConnectionKey: EnvironmentKey {
    static let defaultValue: ExternalAccess? = nil
}

extension EnvironmentValues {
    var externalAccess: ExternalAccess? {
        get { self[ConnectionKey.self] }
        set { self[ConnectionKey.self] = newValue }
    }
}

struct ArchiveLink<Content: View>: View {
    @Environment(\.externalAccess) private var access
    @Environment(\.openURL) private var openURL
    @State private var unavailable = false
    let destination: URL
    var offlineAction: (() -> Void)?
    @ViewBuilder let content: () -> Content

    var body: some View {
        Button(action: follow, label: content)
            .accessibilityAddTraits(.isLink)
            .alert("Website unavailable", isPresented: $unavailable) {
                Button("Copy link") { UIPasteboard.general.url = destination }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You can copy the link to \(destination.shortHost()) and open it later when you have an internet connection.")
            }
    }

    private func follow() {
        if access?.offline == true {
            fallback()
            return
        }
        openURL(destination) { accepted in
            if !accepted { fallback() }
        }
    }

    private func fallback() {
        if let offlineAction { offlineAction() }
        else { unavailable = true }
    }
}
