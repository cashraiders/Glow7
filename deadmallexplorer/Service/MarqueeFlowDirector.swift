import Combine
import Foundation
import Network

enum MarqueeLaneState: Equatable {
    case marqueeNativeLane
    case marqueeExternalLane(URL)
    case marqueeWarmupLane
}

struct MarqueeURLConfig: Decodable {
    let url: URL
}

@MainActor
final class MarqueeFlowDirector: ObservableObject {
    @Published private(set) var activeSurface: MarqueeLaneState = .marqueeWarmupLane
    
    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "MarqueeFlowDirector.path")
    private let http = MarqueeRemoteClient()
    private var isNetworkUnavailable = false
    
    init() {
        if LotDefaults.testing {
            activeSurface = .marqueeNativeLane
            return
        }
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let isUnavailable = path.status == .unsatisfied
            Task { @MainActor [weak self] in
                self?.updateNetworkAvailability(isUnavailable)
            }
        }
        pathMonitor.start(queue: pathQueue)
    }
    
    func marqueeResolveRemoteFlowSurface() async {
        guard activeSurface == .marqueeWarmupLane else { return }
        if LotDefaults.testing {
            activeSurface = .marqueeNativeLane
            return
        }
        
        let started = Date()
        let destination = await marqueeFetchConfiguredRemoteBrowseURL(timeout: 12)
        let remaining = max(0, MarqueeRemoteManifest.shared.warmupSeconds - Date().timeIntervalSince(started))
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        guard !Task.isCancelled, activeSurface == .marqueeWarmupLane else { return }
        
        if let destination, !isNetworkUnavailable {
            activeSurface = .marqueeExternalLane(destination)
            MarqueeRemoteManifest.shared.applyNotificationsIfNeeded()
        } else {
            activeSurface = .marqueeNativeLane
        }
        MarqueePrefsRegistry.isFirstLaunch = false
    }
    
    private func marqueeFetchConfiguredRemoteBrowseURL(timeout: TimeInterval) async -> URL? {
        do {
            let endpoint = try MarqueeCipherBox.marqueeOpenPlaintextStringFromBase64(
                MarqueeLockedPayload.encryptedEndpoint,
                key: MarqueeDerivedKeyRing.derivedKey
            )
            guard let configURL = URL(string: endpoint), MarqueeRemoteClient.isHTTPURL(configURL) else {
                return nil
            }
            
            let configData = try await http.get(configURL, timeout: timeout)
            let json = (try? JSONSerialization.jsonObject(with: configData) as? [String: String]) ?? [:]
            MarqueeRemoteManifest.shared.apply(json)
            
            let destination: URL
            if let decoded = try? JSONDecoder().decode(MarqueeURLConfig.self, from: configData) {
                destination = decoded.url
            } else if let raw = json["url"], let parsed = URL(string: raw) {
                destination = parsed
            } else {
                return nil
            }
            
            let secureDestination = MarqueeRemoteClient.marqueeHTTPSURL(from: destination)
            let response = try await http.getResponse(secureDestination, timeout: timeout)
            guard !marqueePrivacyURLMatches(response.url) else { return nil }
            return secureDestination
        } catch {
            return nil
        }
    }
    
    private func marqueePrivacyURLMatches(_ finalURL: URL) -> Bool {
        let trust = MarqueeTrustPins.userTrust
        if finalURL.absoluteString == trust { return true }
        let trimmedFinal = finalURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let trimmedTrust = trust.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmedFinal == trimmedTrust
    }
    
    private func updateNetworkAvailability(_ isUnavailable: Bool) {
        isNetworkUnavailable = isUnavailable
        if isUnavailable, case .marqueeExternalLane = activeSurface {
            activeSurface = .marqueeNativeLane
        }
    }
    
    deinit {
        pathMonitor.cancel()
    }
}
