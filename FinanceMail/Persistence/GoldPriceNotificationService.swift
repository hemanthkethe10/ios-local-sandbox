import Foundation
import UserNotifications

enum GoldPriceNotificationService {
    static let notificationId = "finance-mail.gold-daily-rate"
    private static let lastNotifiedDayKey = "gold.lastNotifiedDay"
    private static let lastNotifiedPriceKey = "gold.lastNotifiedPriceINR"

    @discardableResult
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    /// Fires a local notification when today's gold rate differs from the last notified print.
    static func notifyIfRateChanged(snapshot: GoldMarketSnapshot, enabled: Bool) async {
        guard enabled else { return }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return
        }

        let defaults = UserDefaults.standard
        let dayKey = dayString(for: snapshot.spot.updatedAt)
        let price = snapshot.spot.inrPer10g24K
        let change = snapshot.spot.changeTodayPercent
        let changeINR = snapshot.spot.changeTodayINRPer10g

        let lastDay = defaults.string(forKey: lastNotifiedDayKey)
        let lastPrice = defaults.object(forKey: lastNotifiedPriceKey) as? Double

        // One notification per calendar day, and only when the printed rate moved.
        if lastDay == dayKey {
            if let lastPrice, abs(lastPrice - price) < 1 {
                return
            }
            // Same day but price refreshed meaningfully — update the banner.
        }

        let direction = change >= 0 ? "up" : "down"
        let arrow = change >= 0 ? "▲" : "▼"

        let content = UNMutableNotificationContent()
        content.title = "Gold rate update"
        let perGram = snapshot.spot.inrPerGram24K
        content.body = """
        Est. India 24K \(perGram.inrString)/g (\(price.inrString)/10g) · \(arrow) \(abs(changeINR).inrString) (\(abs(change).percentString())) \(direction)
        """.replacingOccurrences(of: "\n", with: " ")
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: notificationId,
            content: content,
            trigger: nil // deliver when the live feed updates
        )
        try? await center.add(request)

        defaults.set(dayKey, forKey: lastNotifiedDayKey)
        defaults.set(price, forKey: lastNotifiedPriceKey)
    }

    private static func dayString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
