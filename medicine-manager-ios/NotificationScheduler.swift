import Foundation
import UserNotifications

final class NotificationScheduler {
    static let shared = NotificationScheduler()
    private let center = UNUserNotificationCenter.current()

    static let doseCategoryId = "dose_category"
    static let actionTakeId = "dose_action_take"

    private init() {}

    func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
    }

    func registerCategories() {
        let take = UNNotificationAction(
            identifier: Self.actionTakeId,
            title: "飲んだ",
            options: [.authenticationRequired]
        )
        let category = UNNotificationCategory(
            identifier: Self.doseCategoryId,
            actions: [take],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func clearAllPending() {
        center.removeAllPendingNotificationRequests()
    }

    func cancelDoseNotification(doseEventId: String) {
        let id = "dose-\(doseEventId)"
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    func scheduleDoseNotifications(events: [PatientTodayResponse.DoseEvent]) {
        for ev in events {
            // ✅ 予定だけ通知
            if ev.status != "planned" { continue }

            guard let date = DateUtil.parseISO(ev.plannedAt) else { continue }
            if date <= Date() { continue } // 過去はスキップ

            let content = UNMutableNotificationContent()
            content.title = ev.schedule.medication.name
            content.body = "服用予定です"
            content.sound = .default
            content.categoryIdentifier = Self.doseCategoryId
            content.userInfo = ["doseEventId": ev.id]

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Asia/Tokyo")!

            let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)

            let req = UNNotificationRequest(
                identifier: "dose-\(ev.id)",
                content: content,
                trigger: trigger
            )

            center.add(req)
        }
    }
    
    func rescheduleDoseNotifications(events: [PatientTodayResponse.DoseEvent]) {
        clearAllPending()
        scheduleDoseNotifications(events: events)
    }
}
