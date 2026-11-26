import Foundation

struct SpendOptimizationTip: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let severity: Severity

    enum Severity: String, Equatable, Sendable {
        case high
        case medium
        case low
    }
}

enum SpendOptimizationBuilder {
    static func tips(
        for transactions: [Transaction],
        limit: Int = 5,
        calendar: Calendar = .current
    ) -> [SpendOptimizationTip] {
        var tips: [SpendOptimizationTip] = []
        let month = filtered(transactions, days: 30, calendar: calendar)
        let prev = previousPeriod(transactions, days: 30, calendar: calendar)
        let monthTotal = month.reduce(0.0) { $0 + $1.amount }
        let prevTotal = prev.reduce(0.0) { $0 + $1.amount }

        if monthTotal > 0, prevTotal > 0 {
            let delta = ((monthTotal - prevTotal) / prevTotal) * 100
            if abs(delta) >= 15 {
                let up = delta > 0
                tips.append(
                    SpendOptimizationTip(
                        id: "mom-total",
                        title: up ? "Spending is up vs last month" : "Spending is down vs last month",
                        detail: "Last 30 days \(monthTotal.inrString) vs prior 30 days \(prevTotal.inrString) (\(signed(delta))).",
                        severity: up ? .high : .low
                    )
                )
            }
        }

        let merchants = InsightsCalculator.topMerchants(transactions, limit: 3, days: 30, calendar: calendar)
        if let top = merchants.first, top.percent >= 20 {
            tips.append(
                SpendOptimizationTip(
                    id: "top-merchant",
                    title: "\(top.merchant) is your largest merchant",
                    detail: "\(top.percent.percentString()) of 30-day spend (\(top.total.inrString) across \(top.count) payments). Consider a monthly cap.",
                    severity: top.percent >= 35 ? .high : .medium
                )
            )
        }

        let categories = InsightsCalculator.categoryBreakdown(transactions, days: 30, calendar: calendar)
        if let food = categories.first(where: { $0.category == .food }), food.percent >= 25 {
            tips.append(
                SpendOptimizationTip(
                    id: "food-share",
                    title: "Food is a large share of spend",
                    detail: "Food is \(food.percent.percentString()) (\(food.total.inrString)) of the last 30 days. Batch cooking or fewer delivery orders can cut this fast.",
                    severity: food.percent >= 40 ? .high : .medium
                )
            )
        }

        if let shopping = categories.first(where: { $0.category == .shopping }), shopping.percent >= 30 {
            tips.append(
                SpendOptimizationTip(
                    id: "shopping-share",
                    title: "Shopping is elevated",
                    detail: "Shopping is \(shopping.percent.percentString()) of 30-day spend. A 48-hour wait rule on non-essentials often helps.",
                    severity: .medium
                )
            )
        }

        let foodTxs = month.filter { $0.category == .food }
        if foodTxs.count >= 12 {
            let avg = foodTxs.reduce(0.0) { $0 + $1.amount } / Double(foodTxs.count)
            tips.append(
                SpendOptimizationTip(
                    id: "food-frequency",
                    title: "High food / dining frequency",
                    detail: "\(foodTxs.count) food payments in 30 days (avg \(avg.inrString)). Consolidating 2–3 orders/week can free budget.",
                    severity: .medium
                )
            )
        }

        let channels = InsightsCalculator.channelBreakdown(transactions, days: 30, calendar: calendar)
        if let card = channels.first(where: { $0.channel == .card }), card.percent >= 60 {
            tips.append(
                SpendOptimizationTip(
                    id: "card-heavy",
                    title: "Card-heavy spend mix",
                    detail: "Cards are \(card.percent.percentString()) of payments. Review EMI / revolving balances so interest doesn't erase rewards.",
                    severity: .medium
                )
            )
        }

        // Same-merchant bursts within 24h (possible duplicates / impulse).
        if let burst = burstMerchant(in: month) {
            tips.append(
                SpendOptimizationTip(
                    id: "burst-\(burst.merchant)",
                    title: "Repeat payments at \(burst.merchant)",
                    detail: "\(burst.count) payments totaling \(burst.total.inrString) within 24 hours. Check for duplicates or impulse buys.",
                    severity: .medium
                )
            )
        }

        if monthTotal > 0, InsightsCalculator.averageDaily(transactions, days: 30, calendar: calendar) > 0 {
            let avg = InsightsCalculator.averageDaily(transactions, days: 30, calendar: calendar)
            let projected = avg * Double(daysRemainingInMonth(calendar: calendar))
            tips.append(
                SpendOptimizationTip(
                    id: "run-rate",
                    title: "Month-end run rate",
                    detail: "At \(avg.inrString)/day, remaining days project ~\(projected.inrString) more spend before month end.",
                    severity: .low
                )
            )
        }

        return Array(tips.prefix(limit))
    }

    private static func filtered(_ txs: [Transaction], days: Int, calendar: Calendar) -> [Transaction] {
        let start = calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: .now)) ?? .now
        return txs.filter { $0.date >= start }
    }

    private static func previousPeriod(_ txs: [Transaction], days: Int, calendar: Calendar) -> [Transaction] {
        let end = calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: .now)) ?? .now
        let start = calendar.date(byAdding: .day, value: -(days * 2 - 1), to: calendar.startOfDay(for: .now)) ?? .now
        return txs.filter { $0.date >= start && $0.date < end }
    }

    private static func daysRemainingInMonth(calendar: Calendar) -> Int {
        let now = Date()
        guard let range = calendar.range(of: .day, in: .month, for: now) else { return 0 }
        let day = calendar.component(.day, from: now)
        return max(0, range.count - day)
    }

    private static func burstMerchant(in txs: [Transaction]) -> (merchant: String, count: Int, total: Double)? {
        let sorted = txs.sorted { $0.date < $1.date }
        var best: (merchant: String, count: Int, total: Double)?
        for i in 0..<sorted.count {
            let anchor = sorted[i]
            let windowEnd = anchor.date.addingTimeInterval(24 * 60 * 60)
            let group = sorted.filter {
                SkipRuleMatcher.normalizeMerchant($0.merchant) == SkipRuleMatcher.normalizeMerchant(anchor.merchant)
                    && $0.date >= anchor.date && $0.date <= windowEnd
            }
            if group.count >= 3 {
                let total = group.reduce(0.0) { $0 + $1.amount }
                if best == nil || group.count > best!.count {
                    best = (anchor.merchant, group.count, total)
                }
            }
        }
        return best
    }

    private static func signed(_ value: Double) -> String {
        let sign = value > 0 ? "+" : ""
        return "\(sign)\(value.percentString())"
    }
}
