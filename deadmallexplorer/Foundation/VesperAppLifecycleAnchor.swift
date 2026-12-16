import UIKit
import UserNotifications

public class VesperAppLifecycleAnchor: NSObject, UIApplicationDelegate {
    public func application(
        _ app: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        vesperPrepareUserNotificationCenter(app)
        VesperStoreScoreBroker.shared.vesperIncrementInAppReviewAppLaunchCount()

        app.registerForRemoteNotifications()

        return true
    }

    private func vesperPrepareUserNotificationCenter(_ application: UIApplication) {
        UNUserNotificationCenter.current().delegate = self

        let notePerms: UNAuthorizationOptions = [.alert, .badge, .sound]
        UNUserNotificationCenter.current().requestAuthorization(
            options: notePerms,
            completionHandler: { _, _ in }
        )
    }

    public func application(_ app: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken fcmToken: Data) {
        let tokenParts = fcmToken.map { data in String(format: "%02.2hhx", data) }
        let token = tokenParts.joined()

        UserDefaults.standard.set(token, forKey: "DeviceToken")
    }

    public func application(_ app: UIApplication,
                            didFailToRegisterForRemoteNotificationsWithError error: Error) {
    }
}
