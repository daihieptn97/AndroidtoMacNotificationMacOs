import Foundation
import UserNotifications

final class NotificationDispatcher {
    static let shared = NotificationDispatcher()

    private let center = UNUserNotificationCenter.current()

    private init() {}

    func requestAuthorizationIfNeeded() {
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            self.center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        }
    }

    func deliver(_ payload: NotificationPayload) {
        let content = UNMutableNotificationContent()
        content.title = payload.displayTitle
        content.body = payload.displayBody
        content.subtitle = payload.packageName
        content.userInfo = [
            "packageName": payload.packageName,
            "channelId": payload.channelId,
            "category": payload.category
        ]
        content.sound = payload.ongoing ? nil : .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 0.1, repeats: false)
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }
}
