import Foundation
import UserNotifications

final class MarqueePairedBellRouter {
    typealias MarqueePairedBellTiming = (first: (hour: Int, minute: Int), second: (hour: Int, minute: Int))

    static let shared = MarqueePairedBellRouter()

    private init() {}

    func marqueeScheduleDailyPairedRecurringNotifications(
        title: String,
        body: String,
        identifierPrefix: String,
        startFromDays: Int = 1,
        time: MarqueePairedBellTiming
    ) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)

            guard let startDate = Calendar.current.date(byAdding: .day, value: startFromDays, to: Date()) else {
                return
            }

            self.enqueue(
                center: center,
                title: title,
                body: body,
                identifier: "\(identifierPrefix)first",
                startDate: startDate,
                hour: time.first.hour,
                minute: time.first.minute
            )
            self.enqueue(
                center: center,
                title: title,
                body: body,
                identifier: "\(identifierPrefix)second",
                startDate: startDate,
                hour: time.second.hour,
                minute: time.second.minute
            )
        }
    }

    private func enqueue(
        center: UNUserNotificationCenter,
        title: String,
        body: String,
        identifier: String,
        startDate: Date,
        hour: Int,
        minute: Int
    ) {
        var components = Calendar.current.dateComponents([.year, .month, .day], from: startDate)
        components.hour = hour
        components.minute = minute
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}
