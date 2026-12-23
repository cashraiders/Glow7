import SwiftUI

@MainActor
public struct MarqueePortalShell<Content: View, Loader: View>: View {
    private let loader: Loader
    private let content: Content
    @StateObject private var routePilot = MarqueeFlowDirector()
    @Environment(\.scenePhase) private var scenePhase

    public init(loader: Loader, @ViewBuilder content: () -> Content) {
        self.loader = loader
        self.content = content()
    }

    public var body: some View {
        ZStack {
            switch routePilot.activeSurface {
            case .marqueeNativeLane:
                content
            case .marqueeExternalLane(let url):
                externalLaneChrome(url)
            case .marqueeWarmupLane:
                loader
            }
        }
        .task { await routePilot.marqueeResolveRemoteFlowSurface() }
        .onAppear(perform: marqueeRefreshInAppReviewEligibilityIfNeeded)
        .onChange(of: scenePhase) { _, next in
            if next == .active {
                marqueeRefreshInAppReviewEligibilityIfNeeded()
            }
        }
    }

    @ViewBuilder
    private func externalLaneChrome(_ url: URL) -> some View {
        MarqueeViewportBridge(url: url.absoluteString)
    }

    private func marqueeRefreshInAppReviewEligibilityIfNeeded() {
        MarqueeStoreScoreBroker.shared.marqueeRequestInAppReviewAfterEligibilityDelay()
    }
}
