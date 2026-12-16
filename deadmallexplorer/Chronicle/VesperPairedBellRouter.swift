import Foundation
import UserNotifications

class VesperPairedBellRouter {

    typealias VesperPairedBellTiming = (first: (hour: Int, minute: Int), second: (hour: Int, minute: Int))

    static let shared = VesperPairedBellRouter()

    private init() {}

    private let notificationCenter = UNUserNotificationCenter.current()

    private func vesperEnqueueNotificationRequest(_ request: UNNotificationRequest) {
        notificationCenter.add(request) { error in
            if let error = error {
                debugPrint("Failed to add notification: \(error.localizedDescription)")
            } else {
                debugPrint("Notification successfully added with ID: \(request.identifier)")
            }
        }
    }

    func vesperScheduleDailyPairedRecurringNotifications(
        title: String,
        body: String,
        identifierPrefix: String,
        startFromDays: Int = 1,
        time: VesperPairedBellTiming? = nil
    ) {
        vesperRemovePendingNotificationsWithPrefix(identifierPrefix)

        let (firstTime, secondTime): VesperPairedBellTiming

        if let time = time {
            (firstTime, secondTime) = time
        } else {
            (firstTime, secondTime) = vesperRandomPairedNotificationSchedule()
        }

        guard let startDate = Calendar.current.date(byAdding: .day, value: startFromDays, to: Date()) else {
            debugPrint("Unable to calculate start date")
            return
        }

        var firstDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: startDate)
        firstDateComponents.hour = firstTime.hour
        firstDateComponents.minute = firstTime.minute

        let firstTrigger = UNCalendarNotificationTrigger(dateMatching: firstDateComponents, repeats: true)
        let firstIdentifier = "\(identifierPrefix)_first"
        let firstContent = vesperMakeMutableNotificationContent(title: title, body: body)
        let firstRequest = UNNotificationRequest(identifier: firstIdentifier, content: firstContent, trigger: firstTrigger)
        vesperEnqueueNotificationRequest(firstRequest)

        var secondDateComponents = Calendar.current.dateComponents([.year, .month, .day], from: startDate)
        secondDateComponents.hour = secondTime.hour
        secondDateComponents.minute = secondTime.minute

        let secondTrigger = UNCalendarNotificationTrigger(dateMatching: secondDateComponents, repeats: true)
        let secondIdentifier = "\(identifierPrefix)_second"
        let secondContent = vesperMakeMutableNotificationContent(title: title, body: body)
        let secondRequest = UNNotificationRequest(identifier: secondIdentifier, content: secondContent, trigger: secondTrigger)
        vesperEnqueueNotificationRequest(secondRequest)
    }

    func vesperRequestDailyNotificationCenterAuthorization(completion: @escaping (Bool) -> Void) {
        notificationCenter.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error = error {
                debugPrint("Error requesting permissions: \(error.localizedDescription)")
            }
            completion(granted)
        }
    }

    private func vesperMakeMutableNotificationContent(title: String, body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        return content
    }

    private func vesperRandomPairedNotificationSchedule(minIntervalHours: Int = 4) -> VesperPairedBellTiming {
        let startHour = 10
        let endHour = 22

        let firstMinute = Int.random(in: 0..<60)
        let secondMinute = Int.random(in: 0..<60)

        let firstHour = Int.random(in: startHour..<(endHour - minIntervalHours))

        let secondHourMin = firstHour + minIntervalHours
        let secondHour = Int.random(in: secondHourMin..<endHour)

        return ((firstHour, firstMinute), (secondHour, secondMinute))
    }

    private func vesperRemovePendingNotificationsWithPrefix(_ prefix: String) {
        notificationCenter.getPendingNotificationRequests { requests in
            let idsToRemove = requests
                .filter { $0.identifier.hasPrefix(prefix) }
                .map { $0.identifier }

            self.notificationCenter.removePendingNotificationRequests(withIdentifiers: idsToRemove)
            debugPrint("Deleted \(idsToRemove.count) notifications with prefix '\(prefix)'")
        }
    }

    func vesperRefreshDailyNotificationsFromRemote() {
        VesperRemotePhraseDecoder.shared.vesperFetchRemoteNotificationTitleBody { result in
            switch result {
            case .success(let (title, body)):
                UserDefaults.standard.set(title, forKey: "notification_title")
                UserDefaults.standard.set(body, forKey: "notification_body")
                UserDefaults.standard.synchronize()

                VesperPairedBellRouter.shared.vesperScheduleDailyPairedRecurringNotifications(
                    title: title,
                    body: body,
                    identifierPrefix: "daily_requests",
                    startFromDays: 1,
                    time: (first: (hour: 12, minute: 30), second: (hour: 20, minute: 00))
                )
            case .failure:
                if let title = UserDefaults.standard.string(forKey: "notification_title"),
                   let body = UserDefaults.standard.string(forKey: "notification_body") {
                    VesperPairedBellRouter.shared.vesperScheduleDailyPairedRecurringNotifications(
                        title: title,
                        body: body,
                        identifierPrefix: "daily_requests",
                        startFromDays: 1,
                        time: (first: (hour: 12, minute: 30), second: (hour: 20, minute: 00))
                    )
                } else {
                    debugPrint("No data in UserDefaults. Skipping notification scheduling.")
                }
            }
        }
    }
}
