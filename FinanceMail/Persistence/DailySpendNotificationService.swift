import Foundation
import UserNotifications

enum DailySpendNotificationService {
    static let notificationId = "finance-mail.daily-spend"

    static func last24HoursTotal(in transactions: [Transaction], now: Date = .now) -> Double {
        let start = now.addingTimeInterval(-24 * 60 * 60)
        return transactions
            .filter { $0.date >= start && $0.date <= now }
            .reduce(0) { $0 + $1.amount }
    }

    static func last24HoursCount(in transactions: [Transaction], now: Date = .now) -> Int {
        let start = now.addingTimeInterval(-24 * 60 * 60)
        return transactions.filter { $0.date >= start && $0.date <= now }.count
    }

    @discardableResult
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func refresh(
        transactions: [Transaction],
        enabled: Bool,
        hour: Int,
        minute: Int
    ) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationId])

        guard enabled else { return }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return
        }

        let total = last24HoursTotal(in: transactions)
        let count = last24HoursCount(in: transactions)

        let content = UNMutableNotificationContent()
        content.title = "Daily spend summary"
        if count == 0 {
            content.body = "No spends in the last 24 hours. Nice streak!"
        } else {
            let spendWord = count == 1 ? "spend" : "spends"
            content.body = "You spent \(total.inrString) across \(count) \(spendWord) in the last 24 hours."
        }
        content.sound = .default

        var components = DateComponents()
        components.hour = max(0, min(23, hour))
        components.minute = max(0, min(59, minute))

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: notificationId, content: content, trigger: trigger)
        try? await center.add(request)
    }
}
