import SwiftUI
import UIKit
@preconcurrency import WebKit

@MainActor
struct MarqueeViewportBridge: UIViewRepresentable {
    let url: String
    private let userAgent = marqueeMakeViewportUserAgent()

    func makeUIView(context: Context) -> WKWebView {
        let viewportSurface = WKWebView(frame: .zero, configuration: makeConfiguration())
        applyChrome(viewportSurface, coordinator: context.coordinator)
        loadIfValid(viewportSurface)

        if MarqueeRemoteManifest.shared.pullRefresh {
            let refreshControl = UIRefreshControl()
            refreshControl.addTarget(
                context.coordinator,
                action: #selector(MarqueeViewportPilot.marqueePerformViewportPullToRefresh(_:)),
                for: .valueChanged
            )
            refreshControl.tintColor = .black
            viewportSurface.scrollView.refreshControl = refreshControl
        }

        return viewportSurface
    }

    func updateUIView(_ viewportSurface: WKWebView, context: Context) {}

    func makeCoordinator() -> MarqueeViewportPilot {
        MarqueeViewportPilot(self)
    }

    func marqueeReloadViewportPage(_ viewportSurface: WKWebView) {
        viewportSurface.reload()
    }

    private func makeConfiguration() -> WKWebViewConfiguration {
        let configuration = WKWebViewConfiguration()
        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        configuration.defaultWebpagePreferences = prefs
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        return configuration
    }

    private func applyChrome(_ viewportSurface: WKWebView, coordinator: MarqueeViewportPilot) {
        viewportSurface.navigationDelegate = coordinator
        viewportSurface.customUserAgent = userAgent
        viewportSurface.allowsBackForwardNavigationGestures = MarqueeRemoteManifest.shared.navGestures
        viewportSurface.scrollView.showsHorizontalScrollIndicator = false
    }

    private func loadIfValid(_ viewportSurface: WKWebView) {
        guard let url = URL(string: url) else { return }
        viewportSurface.load(URLRequest(url: MarqueeRemoteClient.marqueeHTTPSURL(from: url)))
    }
}

@MainActor
final class MarqueeViewportPilot: NSObject, WKNavigationDelegate {
    let pane: MarqueeViewportBridge

    init(_ pane: MarqueeViewportBridge) {
        self.pane = pane
    }

    @objc func marqueePerformViewportPullToRefresh(_ sender: UIRefreshControl) {
        if let viewportSurface = sender.marqueeFirstSuperview(matching: WKWebView.self) {
            pane.marqueeReloadViewportPage(viewportSurface)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            sender.endRefreshing()
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
    ) {
        if let requestURL = navigationAction.request.url {
            MarqueePrefsRegistry.lastBrowseURL = pane.url
            if requestURL.scheme?.lowercased() == "http" {
                webView.load(URLRequest(url: MarqueeRemoteClient.marqueeHTTPSURL(from: requestURL)))
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(navigationPolicy(for: navigationAction))
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MarqueeStoreScoreBroker.shared.marqueeRequestInAppReviewAfterEligibilityDelay()
    }

    private func navigationPolicy(for navigationAction: WKNavigationAction) -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url, let scheme = url.scheme else {
            return .allow
        }
        let externalSchemes = ["tel", "mailto", "tg", "phonepe", "paytmmp"]
        if externalSchemes.contains(scheme) {
            UIApplication.shared.open(url)
            return .cancel
        }
        if scheme.lowercased() == "http" {
            return .cancel
        }
        return .allow
    }
}

extension UIView {
    func marqueeFirstSuperview<T: UIView>(matching type: T.Type) -> T? {
        if let view = self as? T {
            return view
        }
        return superview?.marqueeFirstSuperview(matching: type)
    }
}

@MainActor
private func marqueeMakeViewportUserAgent() -> String {
    let device = UIDevice.current
    let osVersion = device.systemVersion.replacingOccurrences(of: ".", with: "_")
    return """
    Mozilla/5.0 (\(device.model); CPU \(device.model) OS \(osVersion) like Mac OS X) \
    AppleWebKit/605.1.15 (KHTML, like Gecko) Version/\(device.systemVersion) Mobile/15E148 Safari/604.1
    """
}
