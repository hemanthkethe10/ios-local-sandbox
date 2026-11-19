import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]

    private var daily: [DailySpend] { InsightsCalculator.dailyTotals(transactions) }
    private var categories: [CategorySpend] { InsightsCalculator.categoryBreakdown(transactions) }
    private var merchants: [MerchantSpend] { InsightsCalculator.topMerchants(transactions) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    totalsRow
                    dailyChartCard
                    categoryChartCard
                    merchantsCard
                }
                .padding(20)
            }
            .financeBackground()
            .navigationTitle("Insights")
        }
    }

    private var totalsRow: some View {
        HStack(spacing: 12) {
            totalChip(title: "Today", value: InsightsCalculator.todayTotal(transactions))
            totalChip(title: "7 days", value: InsightsCalculator.weekTotal(transactions))
            totalChip(title: "30 days", value: InsightsCalculator.monthTotal(transactions))
        }
    }

    private func totalChip(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(value.inrString)
                .font(.headline.monospacedDigit())
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var dailyChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Daily spend")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Chart(daily) { item in
                BarMark(
                    x: .value("Day", item.date, unit: .day),
                    y: .value("Amount", item.total)
                )
                .foregroundStyle(Theme.accent.gradient)
            }
            .frame(height: 180)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 3)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var categoryChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("By category (30 days)")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            if categories.isEmpty {
                Text("No categorized spends yet.")
                    .foregroundStyle(Theme.muted)
            } else {
                Chart(categories) { item in
                    SectorMark(
                        angle: .value("Amount", item.total),
                        innerRadius: .ratio(0.55),
                        angularInset: 1.5
                    )
                    .foregroundStyle(by: .value("Category", item.category.displayName))
                }
                .frame(height: 220)
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var merchantsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top merchants")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            if merchants.isEmpty {
                Text("No merchant data yet.")
                    .foregroundStyle(Theme.muted)
            } else {
                ForEach(merchants) { item in
                    HStack {
                        Text(item.merchant)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(item.total.inrString)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
