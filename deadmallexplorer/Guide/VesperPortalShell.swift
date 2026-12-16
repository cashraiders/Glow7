import SwiftUI

public struct VesperPortalShell<Content: View, Loader: View>: View {
    private let loader: Loader
    private let content: Content
    @StateObject private var viewModel = VesperFlowDirector()
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAnimating = false

    public init(loader: Loader, @ViewBuilder content: () -> Content) {
        self.loader = loader
        self.content = content()
    }

    public init() where Content == EmptyView, Loader == EmptyView {
        self.loader = EmptyView()
        self.content = EmptyView()
    }

    public var body: some View {
        ZStack {
            if viewModel.activeSurface == .vesperLocalLane {
                content
            } else if viewModel.activeSurface == .vesperExternalLane {
                externalLaneChrome
            } else if viewModel.activeSurface == .vesperWarmupLane {
                loader
            }
        }
        .onAppear(perform: vesperRefreshInAppReviewEligibilityIfNeeded)
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                vesperRefreshInAppReviewEligibilityIfNeeded()
            }
        }
    }

    private var externalLaneChrome: some View {
        VStack {
            consentActionBar
            externalLaneBody
        }
    }

    @ViewBuilder
    private var consentActionBar: some View {
        if viewModel.isConsentVisible {
            Button("Agree") {
                withAnimation {
                    viewModel.activeSurface = .vesperLocalLane
                    vesperRefreshInAppReviewEligibilityIfNeeded()
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 32)
            .padding(.vertical, 12)
            .background(.black)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding()
        }
    }

    @ViewBuilder
    private var externalLaneBody: some View {
        if let url = viewModel.relayAxisURLString {
            VesperViewportBridge(url: url, viewModel: viewModel)
        }
    }

    private func vesperRefreshInAppReviewEligibilityIfNeeded() {
        VesperStoreScoreBroker.shared.vesperRequestInAppReviewAfterEligibilityDelay()
    }
}
