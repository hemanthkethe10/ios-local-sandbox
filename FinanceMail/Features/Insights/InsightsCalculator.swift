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
    let percent: Double
}

struct MerchantSpend: Identifiable {
    let id: String
    let merchant: String
    let total: Double
    let percent: Double
    let count: Int
}

struct ChannelSpend: Identifiable {
    let id: String
    let channel: PaymentChannel
    let total: Double
    let percent: Double
}

struct MonthSpend: Identifiable {
    let id: String
    let label: String
    let start: Date
    let total: Double
}

struct WeekdaySpend: Identifiable {
    let id: Int
    let weekday: Int
    let label: String
    let average: Double
    let total: Double
    let count: Int
}

struct CategoryTrendPoint: Identifiable {
    let id: String
    let weekStart: Date
    let category: SpendCategory
    let total: Double
}

enum InsightsDayRange: Int, CaseIterable, Identifiable {
    case seven = 7
    case thirty = 30
    case ninety = 90

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .seven: return "7D"
        case .thirty: return "30D"
        case .ninety: return "90D"
        }
    }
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

    static func last24HoursTotal(_ transactions: [Transaction], now: Date = .now) -> Double {
        DailySpendNotificationService.last24HoursTotal(in: transactions, now: now)
    }

    static func averageDaily(_ transactions: [Transaction], days: Int = 30, calendar: Calendar = .current) -> Double {
        guard days > 0 else { return 0 }
        return monthTotal(transactions, calendar: calendar) / Double(days)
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
        let grandTotal = map.values.reduce(0, +)
        return map
            .map {
                CategorySpend(
                    id: $0.key.rawValue,
                    category: $0.key,
                    total: $0.value,
                    percent: grandTotal > 0 ? ($0.value / grandTotal) * 100 : 0
                )
            }
            .sorted { $0.total > $1.total }
    }

    static func topMerchants(_ transactions: [Transaction], limit: Int = 8, days: Int = 30, calendar: Calendar = .current) -> [MerchantSpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var totals: [String: Double] = [:]
        var counts: [String: Int] = [:]
        var displayNames: [String: String] = [:]

        for tx in transactions where tx.date >= start {
            let key = SkipRuleMatcher.normalizeMerchant(tx.merchant)
            totals[key, default: 0] += tx.amount
            counts[key, default: 0] += 1
            if displayNames[key] == nil {
                displayNames[key] = tx.merchant
            }
        }

        let grandTotal = totals.values.reduce(0, +)
        return totals
            .map { key, total in
                MerchantSpend(
                    id: key,
                    merchant: displayNames[key] ?? key,
                    total: total,
                    percent: grandTotal > 0 ? (total / grandTotal) * 100 : 0,
                    count: counts[key] ?? 0
                )
            }
            .sorted { $0.total > $1.total }
            .prefix(limit)
            .map { $0 }
    }

    static func channelBreakdown(_ transactions: [Transaction], days: Int = 30, calendar: Calendar = .current) -> [ChannelSpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var map: [PaymentChannel: Double] = [:]
        for tx in transactions where tx.date >= start {
            map[tx.channel, default: 0] += tx.amount
        }
        let grandTotal = map.values.reduce(0, +)
        return map
            .map {
                ChannelSpend(
                    id: $0.key.rawValue,
                    channel: $0.key,
                    total: $0.value,
                    percent: grandTotal > 0 ? ($0.value / grandTotal) * 100 : 0
                )
            }
            .sorted { $0.total > $1.total }
    }

    static func monthComparison(_ transactions: [Transaction], calendar: Calendar = .current) -> [MonthSpend] {
        let now = Date()
        let thisStart = calendar.date(from: calendar.dateComponents([.year, .month], from: now)) ?? now
        let lastStart = calendar.date(byAdding: .month, value: -1, to: thisStart) ?? now
        let lastEnd = calendar.date(byAdding: .day, value: -1, to: thisStart) ?? now

        let thisTotal = transactions.filter { $0.date >= thisStart }.reduce(0.0) { $0 + $1.amount }
        let lastTotal = transactions
            .filter { $0.date >= lastStart && $0.date <= lastEnd }
            .reduce(0.0) { $0 + $1.amount }

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM"
        return [
            MonthSpend(id: "last", label: formatter.string(from: lastStart), start: lastStart, total: lastTotal),
            MonthSpend(id: "this", label: formatter.string(from: thisStart), start: thisStart, total: thisTotal)
        ]
    }

    static func weekdayAverages(_ transactions: [Transaction], days: Int = 60, calendar: Calendar = .current) -> [WeekdaySpend] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        var totals: [Int: Double] = [:]
        var counts: [Int: Int] = [:]
        for weekday in 1...7 {
            totals[weekday] = 0
            counts[weekday] = 0
        }

        var dayBuckets: [Date: Double] = [:]
        for tx in transactions where tx.date >= start {
            let day = calendar.startOfDay(for: tx.date)
            dayBuckets[day, default: 0] += tx.amount
        }
        for (day, total) in dayBuckets {
            let weekday = calendar.component(.weekday, from: day)
            totals[weekday, default: 0] += total
            counts[weekday, default: 0] += 1
        }

        let symbols = calendar.shortWeekdaySymbols
        return (1...7).map { weekday in
            let count = counts[weekday] ?? 0
            let total = totals[weekday] ?? 0
            return WeekdaySpend(
                id: weekday,
                weekday: weekday,
                label: symbols[weekday - 1],
                average: count > 0 ? total / Double(count) : 0,
                total: total,
                count: count
            )
        }
    }

    static func categoryTrends(
        _ transactions: [Transaction],
        weeks: Int = 8,
        calendar: Calendar = .current
    ) -> [CategoryTrendPoint] {
        let today = calendar.startOfDay(for: .now)
        guard let rangeStart = calendar.date(byAdding: .day, value: -(weeks * 7 - 1), to: today) else {
            return []
        }

        var map: [String: CategoryTrendPoint] = [:]
        for tx in transactions where tx.date >= rangeStart {
            let weekStart = startOfWeek(for: tx.date, calendar: calendar)
            let key = "\(weekStart.timeIntervalSince1970)-\(tx.category.rawValue)"
            let existing = map[key]
            map[key] = CategoryTrendPoint(
                id: key,
                weekStart: weekStart,
                category: tx.category,
                total: (existing?.total ?? 0) + tx.amount
            )
        }
        return map.values.sorted {
            if $0.weekStart != $1.weekStart { return $0.weekStart < $1.weekStart }
            return $0.category.displayName < $1.category.displayName
        }
    }

    private static func startOfWeek(for date: Date, calendar: Calendar) -> Date {
        let comps = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return calendar.date(from: comps) ?? calendar.startOfDay(for: date)
    }
}
