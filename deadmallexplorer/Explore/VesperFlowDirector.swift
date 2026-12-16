import Foundation
import Network
import Combine

@MainActor
final class VesperFlowDirector: ObservableObject {
    @Published var activeSurface: VesperLaneState = .vesperWarmupLane
    @Published var connectivityWarning = false
    @Published var relayAxisURLString: String?
    @Published var isConsentVisible = false
    
    private let logger = NWPathMonitor()
    private let flow = DispatchQueue(label: "VesperFlowDirectorNetworkPathQueue")
    
    private var didResolveRemote: Bool = false
    
    init() {
        vesperObserveRemoteFlowNetworkPath()
        vesperBeginRemoteFlowSurfaceResolution()
    }
    
    private func vesperBeginRemoteFlowSurfaceResolution() {
        Task { await vesperResolveRemoteFlowSurface() }
    }
    
    private func vesperResolveRemoteFlowSurface() async {
        let started = Date()
        let url = await vesperFetchConfiguredRemoteBrowseURL()
        let warmup = VesperRemoteManifest.shared.warmupSeconds
        let elapsed = Date().timeIntervalSince(started)
        let remaining = max(0, warmup - elapsed)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        
        if let url {
            didResolveRemote = true
            relayAxisURLString = url.absoluteString
            isConsentVisible = VesperRemoteManifest.shared.showAgree
            activeSurface = .vesperExternalLane
            VesperRemoteManifest.shared.applyNotificationsIfNeeded()
        } else {
            activeSurface = .vesperLocalLane
        }
        VesperPrefsRegistry.shared.isFirstLaunch = false
    }
    
    private func vesperObserveRemoteFlowNetworkPath() {
        logger.pathUpdateHandler = { [weak self] path in
            guard path.status == .unsatisfied else { return }
            DispatchQueue.main.async {
                self?.connectivityWarning = true
                self?.activeSurface = .vesperLocalLane
            }
        }
        logger.start(queue: flow)
    }
    
    func vesperFetchConfiguredRemoteBrowseURL() async -> URL? {
        do {
            guard let configUrl = URL(string: try VesperCipherBox.vesperOpenPlaintextStringFromBase64(
                VesperLockedPayload.encryptedEndpoint,
                key: VesperDerivedKeyRing.derivedKey
            )) else {
                vesperFallbackRemoteFlowToContentSurface()
                return nil
            }
            
            var request = URLRequest(url: configUrl)
            request.timeoutInterval = TimeInterval.random(in: 9...12)
            
            let (data, _) = try await URLSession.shared.data(for: request)
            
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: String],
                  let urlString = json["url"],
                  let url = URL(string: urlString) else {
                vesperFallbackRemoteFlowToContentSurface()
                return nil
            }
            
            VesperRemoteManifest.shared.apply(json)
            
            var tempRequest = URLRequest(url: url)
            let (_, response) = try await URLSession.shared.data(for: tempRequest)
            if let finalURL = response.url,
               finalURL.absoluteString == VesperTrustPins.userTrust {
                vesperFallbackRemoteFlowToContentSurface()
                return nil
            }
            
            return url
        } catch {
            vesperFallbackRemoteFlowToContentSurface()
            return nil
        }
    }
    
    private func vesperFallbackRemoteFlowToContentSurface() {
        activeSurface = .vesperLocalLane
    }
    
    deinit {
        logger.cancel()
    }
}
