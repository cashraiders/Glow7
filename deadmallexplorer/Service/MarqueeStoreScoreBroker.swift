import StoreKit
import SwiftUI
import UIKit

final class MarqueeStoreScoreBroker {
    static let shared = MarqueeStoreScoreBroker()
    @AppStorage("APP_LAUNCH_COUNT") private var appLaunchCount = 0
    @AppStorage("LAST_RATING_REQUEST") private var lastRatingRequest = Date.distantPast.timeIntervalSince1970
    @AppStorage("RATING_REQUEST_COUNT") private var ratingRequestCount = 0

    private let minLaunchesBeforeRating = 2
    private let minDaysBetweenRequests = 1.0
    private let maxRatingRequests = 5
    private var hasShowedRating = false

    private init() {}

    func marqueeIncrementInAppReviewAppLaunchCount() {
        appLaunchCount += 1
    }

    func marqueeRequestInAppReviewAfterEligibilityDelay() {
        guard !LotDefaults.testing, MarqueeRemoteManifest.shared.reviewEnabled else { return }
        let daysSinceLastRequest = Date().timeIntervalSince1970 - lastRatingRequest
        let meets = appLaunchCount >= minLaunchesBeforeRating &&
            (daysSinceLastRequest / 86400) >= minDaysBetweenRequests &&
            ratingRequestCount < maxRatingRequests &&
            !hasShowedRating
        guard meets else { return }
        hasShowedRating = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.marqueePresentInAppStoreReviewIfPossible()
        }
    }

    private func marqueePresentInAppStoreReviewIfPossible() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
        }) as? UIWindowScene else { return }

        SKStoreReviewController.requestReview(in: scene)
        lastRatingRequest = Date().timeIntervalSince1970
        ratingRequestCount += 1
    }
}
