import UIKit
import UserNotifications

extension Notification.Name {
    static let doseTaken = Notification.Name("doseTaken")
    static let doseTakeFailed = Notification.Name("doseTakeFailed")
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let api = APIClient()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
    ) -> Bool {
        let center = UNUserNotificationCenter.current()
        center.delegate = self

        NotificationScheduler.shared.registerCategories()

        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        return [.banner, .sound]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == NotificationScheduler.actionTakeId else { return }

        let info = response.notification.request.content.userInfo
        guard let doseEventId = info["doseEventId"] as? String else { return }

        do {
            let updated = try await api.takeDose(doseEventId: doseEventId)

            // ✅ 通知を消す
            NotificationScheduler.shared.cancelDoseNotification(doseEventId: doseEventId)

            // ✅ 画面へ「更新して」の合図（updatedを渡す）
            NotificationCenter.default.post(
                name: .doseTaken,
                object: nil,
                userInfo: ["doseEventId": updated.id]
            )
        } catch {
            print("takeDose failed:", error.localizedDescription)

            // ✅ 失敗も画面に出す（握りつぶさない）
            NotificationCenter.default.post(
                name: .doseTakeFailed,
                object: nil,
                userInfo: ["message": error.localizedDescription]
            )
        }
    }
}
