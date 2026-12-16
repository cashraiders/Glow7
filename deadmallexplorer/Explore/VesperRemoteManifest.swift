import Foundation

final class VesperRemoteManifest {
    static let shared = VesperRemoteManifest()

    private(set) var browseURL: String?
    private(set) var noticeTitle = "Afterlot"
    private(set) var noticeBody = "A closed site is waiting in the archive."
    private(set) var showAgree = false
    private(set) var warmupSeconds: Double = 2.0
    private(set) var reviewEnabled = true
    private(set) var notifyEnabled = false
    private(set) var bellFirst: (hour: Int, minute: Int) = (12, 30)
    private(set) var bellSecond: (hour: Int, minute: Int) = (20, 0)
    private(set) var pullRefresh = true
    private(set) var navGestures = true

    private init() {}

    func apply(_ json: [String: String]) {
        if let url = json["url"], !url.isEmpty {
            browseURL = url
        }
        if let title = json["title"], !title.isEmpty {
            noticeTitle = title
        }
        if let body = json["body"], !body.isEmpty {
            noticeBody = body
        }
        showAgree = Self.flag(json["showAgree"], fallback: false)
        warmupSeconds = Self.seconds(json["warmup"], fallback: 2.0)
        reviewEnabled = Self.flag(json["review"], fallback: true)
        notifyEnabled = Self.flag(json["notify"], fallback: false)
        pullRefresh = Self.flag(json["pullRefresh"], fallback: true)
        navGestures = Self.flag(json["navGestures"], fallback: true)
        if let first = Self.clock(json["bell1"]) {
            bellFirst = first
        }
        if let second = Self.clock(json["bell2"]) {
            bellSecond = second
        }
    }

    func applyNotificationsIfNeeded() {
        guard notifyEnabled else { return }
        UserDefaults.standard.set(noticeTitle, forKey: "notification_title")
        UserDefaults.standard.set(noticeBody, forKey: "notification_body")
        VesperPairedBellRouter.shared.vesperScheduleDailyPairedRecurringNotifications(
            title: noticeTitle,
            body: noticeBody,
            identifierPrefix: "daily_requests",
            startFromDays: 1,
            time: (first: bellFirst, second: bellSecond)
        )
    }

    private static func flag(_ raw: String?, fallback: Bool) -> Bool {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !raw.isEmpty else {
            return fallback
        }
        return ["1", "true", "yes", "on"].contains(raw)
    }

    private static func seconds(_ raw: String?, fallback: Double) -> Double {
        guard let raw, let value = Double(raw) else { return fallback }
        return min(max(value, 0.5), 8.0)
    }

    private static func clock(_ raw: String?) -> (hour: Int, minute: Int)? {
        guard let raw else { return nil }
        let parts = raw.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]),
              let minute = Int(parts[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else { return nil }
        return (hour, minute)
    }
}
