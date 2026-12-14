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

    /// Tanılama: teslim edilmiş ve bekleyen bildirimleri yazdırır (`NamazVakti --list-notifications`).
    func printAll() async {
        let f = DateFormatter()
        f.dateFormat = "dd.MM HH:mm:ss"
        let delivered = await center.deliveredNotifications().sorted { $0.date < $1.date }
        print("Teslim edilen (\(delivered.count)):")
        for n in delivered {
            print("  \(f.string(from: n.date))  [\(n.request.identifier)]  \(n.request.content.title)")
        }
        let pending = await center.pendingNotificationRequests()
        let rows = pending.map { r -> (Date?, String) in
            let date = (r.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            return (date, "[\(r.identifier)]  \(r.content.title)")
        }.sorted { ($0.0 ?? .distantFuture) < ($1.0 ?? .distantFuture) }
        print("Bekleyen (\(pending.count)):")
        for (date, text) in rows {
            print("  \(date.map(f.string(from:)) ?? "?")  \(text)")
        }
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

    private var scheduledKey: String?

    /// Yalnızca sıradaki TEK bildirimi zamanlar; o gelince bir sonraki zamanlanır.
    /// macOS bekleyen bildirimleri uygulamanın derlemesine (imzasına) bağlı tuttuğundan, çok sayıda
    /// bildirimi önceden zamanlamak yeniden derlemelerden sonra eski kopyaların da gelmesine yol açar.
    func schedule(next event: PrayerEvent?, minutesBefore: Int, timeZone: TimeZone, place: String?) {
        guard let event else {
            if scheduledKey != "" {
                scheduledKey = ""
                center.removeAllPendingNotificationRequests()
            }
            return
        }

        let fire = event.date.addingTimeInterval(-Double(minutesBefore) * 60)
        let title = "\(event.prayer.name) vaktine \(minutesBefore) dakika kaldı"
        let body = "\(event.prayer.name) \(Fmt.time(event.date, timeZone))" + (place.map { " · \($0)" } ?? "")
        let key = "\(Int(fire.timeIntervalSince1970))|\(title)|\(body)"
        guard key != scheduledKey else { return }
        scheduledKey = key

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let request = UNNotificationRequest(
            identifier: "\(event.prayer.rawValue)-\(Int(event.date.timeIntervalSince1970))",
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
        center.removeAllPendingNotificationRequests()
        center.add(request)
    }

    /// Bu derlemenin bekleyen bildirimlerini siler (`NamazVakti --clear-notifications`).
    /// build.sh, eski sürümü değiştirmeden önce çağırır.
    func clearPending() async {
        center.removeAllPendingNotificationRequests()
        for _ in 0..<20 {
            if await center.pendingNotificationRequests().isEmpty { return }
            try? await Task.sleep(for: .milliseconds(100))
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
