import Foundation
import StoreKit
import SwiftUI

final class VesperStoreScoreBroker {
    static let shared = VesperStoreScoreBroker()
    @AppStorage("APP_LAUNCH_COUNT") private var appLaunchCount = 0
    @AppStorage("LAST_RATING_REQUEST") private var lastRatingRequest = Date.distantPast.timeIntervalSince1970
    @AppStorage("RATING_REQUEST_COUNT") private var ratingRequestCount = 0

    private let minLaunchesBeforeRating = 2
    private let minDaysBetweenRequests = 1.0
    private let maxRatingRequests = 5
    private var hasShowedRating = false

    private init() {}

    func vesperIncrementInAppReviewAppLaunchCount() {
        appLaunchCount += 1
    }

    func vesperCanPresentInAppRatingRequest() -> Bool {
        let daysSinceLastRequest = Date().timeIntervalSince1970 - lastRatingRequest
        let meets = appLaunchCount >= minLaunchesBeforeRating &&
        (daysSinceLastRequest / 86400) >= minDaysBetweenRequests &&
        ratingRequestCount < maxRatingRequests &&
        !hasShowedRating

        return meets
    }

    func vesperPresentInAppStoreReviewIfPossible() {
        guard let scene = UIApplication.shared.connectedScenes.first(where: {
            $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
        }) as? UIWindowScene else { return }

        SKStoreReviewController.requestReview(in: scene)
        lastRatingRequest = Date().timeIntervalSince1970
        ratingRequestCount += 1
    }

    func vesperRequestInAppReviewAfterEligibilityDelay() {
        guard VesperRemoteManifest.shared.reviewEnabled else { return }
        guard vesperCanPresentInAppRatingRequest() else { return }
        hasShowedRating = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.vesperPresentInAppStoreReviewIfPossible()
        }
    }
}
