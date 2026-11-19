import Foundation

struct DailySpend: Identifiable {
    let id: Date
    let date: Date
    let total: Double
}

struct CategorySpend: Identifiable {
    let id: String
    let category: SpendCategory
    let total: Double
}

struct MerchantSpend: Identifiable {
    let id: String
    let merchant: String
    let total: Double
}

enum InsightsCalculator {
    static func total(in transactions: [Transaction], from start: Date, to end: Date = .now) -> Double {
        transactions
            .filter { $0.date >= start && $0.date <= end }
            .reduce(0) { $0 + $1.amount }
    }

    static func todayTotal(_ transactions: [Transaction], calendar: Calendar = .current) -> Double {
        let start = calendar.startOfDay(for: .now)
        return total(in: transactions, from: start)
    }

    static func weekTotal(_ transactions: [Transaction], calendar: Calendar = .current) -> Double {
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: .now)) ?? .now
        return total(in: transactions, from: start)
    }

    static func monthTotal(_ transactions: [Transaction], calendar: Calendar = .current) -> Double {
        let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: .now)) ?? .now
        return total(in: transactions, from: start)
    }

    static func dailyTotals(_ transactions: [Transaction], days: Int = 14, calendar: Calendar = .current) -> [DailySpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var buckets: [Date: Double] = [:]
        for offset in 0..<days {
            if let day = calendar.date(byAdding: .day, value: offset, to: start) {
                buckets[day] = 0
            }
        }
        for tx in transactions where tx.date >= start {
            let day = calendar.startOfDay(for: tx.date)
            buckets[day, default: 0] += tx.amount
        }
        return buckets.keys.sorted().map { DailySpend(id: $0, date: $0, total: buckets[$0] ?? 0) }
    }

    static func categoryBreakdown(_ transactions: [Transaction], days: Int = 30, calendar: Calendar = .current) -> [CategorySpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var map: [SpendCategory: Double] = [:]
        for tx in transactions where tx.date >= start {
            map[tx.category, default: 0] += tx.amount
        }
        return map
            .map { CategorySpend(id: $0.key.rawValue, category: $0.key, total: $0.value) }
            .sorted { $0.total > $1.total }
    }

    static func topMerchants(_ transactions: [Transaction], limit: Int = 5, days: Int = 30, calendar: Calendar = .current) -> [MerchantSpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var map: [String: Double] = [:]
        for tx in transactions where tx.date >= start {
            map[tx.merchant, default: 0] += tx.amount
        }
        return map
            .map { MerchantSpend(id: $0.key, merchant: $0.key, total: $0.value) }
            .sorted { $0.total > $1.total }
            .prefix(limit)
            .map { $0 }
    }
}
