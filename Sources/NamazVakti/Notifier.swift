import Foundation
import UserNotifications

/// Bildirimler macOS'a önceden zamanlanır; uygulama o an meşgul/uykuda olsa da zamanında gelir.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private var center: UNUserNotificationCenter { .current() }

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    func isDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    /// Görünümü denemek için: `NamazVakti --test-notification`
    func sendTest() async {
        let content = UNMutableNotificationContent()
        content.title = "Namaz Vakti test bildirimi"
        content.body = "Vakit bildirimleri bu şekilde görünür."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "test-\(Int(Date.now.timeIntervalSince1970))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        try? await center.add(request)
    }

    func schedule(_ events: [PrayerEvent], minutesBefore: Int, enabled: Bool, timeZone: TimeZone, place: String?) {
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        let now = Date.now
        for event in events {
            let fire = event.date.addingTimeInterval(-Double(minutesBefore) * 60)
            guard fire > now.addingTimeInterval(5) else { continue }

            let content = UNMutableNotificationContent()
            content.title = "\(event.prayer.name) vaktine \(minutesBefore) dakika kaldı"
            content.body = "\(event.prayer.name) \(Fmt.time(event.date, timeZone))" + (place.map { " · \($0)" } ?? "")
            content.sound = .default

            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
            let request = UNNotificationRequest(
                identifier: "\(event.prayer.rawValue)-\(Int(event.date.timeIntervalSince1970))",
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            )
            center.add(request)
        }
    }

    /// Panel açıkken de bildirimi göster.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
