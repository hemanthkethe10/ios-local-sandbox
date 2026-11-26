import Foundation
import UserNotifications

enum BillDueNotificationService {
    private static let idPrefix = "finance-mail.bill-due."

    @discardableResult
    static func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    static func refresh(bills: [CreditCardBill], enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        guard enabled else { return }

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral else {
            return
        }

        let upcoming = bills.filter { bill in
            guard !bill.isPaid, let due = bill.dueDate else { return false }
            return due >= Calendar.current.startOfDay(for: .now)
        }

        for bill in upcoming {
            guard let due = bill.dueDate else { continue }
            for offset in [3, 1, 0] {
                guard let fireDay = Calendar.current.date(byAdding: .day, value: -offset, to: due) else {
                    continue
                }
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: fireDay)
                comps.hour = 10
                comps.minute = 0

                guard let fireDate = Calendar.current.date(from: comps), fireDate > .now else {
                    continue
                }

                let content = UNMutableNotificationContent()
                let card = bill.cardLast4.isEmpty ? "" : " · ••\(bill.cardLast4)"
                content.title = offset == 0 ? "Credit card due today" : "Credit card due in \(offset) day\(offset == 1 ? "" : "s")"
                content.body = "\(bill.issuer)\(card): \(bill.totalDue.inrString) due \(due.formatted(date: .abbreviated, time: .omitted))"
                content.sound = .default

                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let id = "\(idPrefix)\(bill.id).d\(offset)"
                let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
                try? await center.add(request)
            }
        }
    }
}
