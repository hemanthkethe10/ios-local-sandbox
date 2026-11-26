import SwiftUI
import SwiftData
import Charts

struct InsightsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \CreditCardBill.dueDate, order: .forward) private var bills: [CreditCardBill]
    @State private var showSettings = false
    @State private var dayRange: InsightsDayRange = .thirty

    private var daily: [DailySpend] { InsightsCalculator.dailyTotals(transactions, days: dayRange.rawValue) }
    private var categories: [CategorySpend] { InsightsCalculator.categoryBreakdown(transactions) }
    private var merchants: [MerchantSpend] { InsightsCalculator.topMerchants(transactions) }
    private var channels: [ChannelSpend] { InsightsCalculator.channelBreakdown(transactions) }
    private var months: [MonthSpend] { InsightsCalculator.monthComparison(transactions) }
    private var weekdays: [WeekdaySpend] { InsightsCalculator.weekdayAverages(transactions) }
    private var categoryTrends: [CategoryTrendPoint] {
        InsightsCalculator.categoryTrends(transactions).filter { point in
            let top = Set(categories.prefix(4).map(\.category))
            return top.contains(point.category)
        }
    }
    private var tips: [SpendOptimizationTip] { SpendOptimizationBuilder.tips(for: transactions) }
    private var monthTotal: Double { InsightsCalculator.monthTotal(transactions) }
    private var upcomingBills: [CreditCardBill] {
        bills.filter { bill in
            guard !bill.isPaid else { return false }
            guard let due = bill.dueDate else { return true }
            return due >= Calendar.current.startOfDay(for: .now).addingTimeInterval(-2 * 24 * 60 * 60)
        }
        .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var monthTransactionCount: Int {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: .now)) ?? .now
        return transactions.filter { $0.date >= start }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    totalsRow
                    if !tips.isEmpty {
                        optimizeCard
                    }
                    if !upcomingBills.isEmpty {
                        billsCard
                    }
                    dailyChartCard
                    monthCompareCard
                    weekdayCard
                    categoryChartCard
                    categoryTrendCard
                    merchantChartCard
                    channelChartCard
                }
                .padding(20)
            }
            .financeBackground()
            .navigationTitle("Insights")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settings)
            }
            .onAppear {
                // #region agent log
                AgentDebugLog.log(
                    "Insights appeared",
                    hypothesisId: "H3",
                    location: "InsightsView.swift:onAppear",
                    data: [
                        "txCount": transactions.count,
                        "tipCount": tips.count,
                        "billCount": bills.count,
                        "upcomingBillCount": upcomingBills.count,
                        "categoryCount": categories.count,
                        "dayRange": dayRange.rawValue
                    ]
                )
                // #endregion
                Task {
                    await BillDueNotificationService.refresh(
                        bills: Array(bills),
                        enabled: settings.billDueNotificationsEnabled
                    )
                }
            }
        }
    }

    private var totalsRow: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                totalChip(title: "Today", value: InsightsCalculator.todayTotal(transactions))
                totalChip(title: "24 hours", value: InsightsCalculator.last24HoursTotal(transactions))
            }
            HStack(spacing: 12) {
                totalChip(title: "7 days", value: InsightsCalculator.weekTotal(transactions))
                totalChip(title: "30 days", value: monthTotal)
            }
            HStack(spacing: 12) {
                totalChip(title: "Avg / day", value: InsightsCalculator.averageDaily(transactions))
                totalChip(
                    title: "Transactions",
                    valueLabel: "\(monthTransactionCount)"
                )
            }
        }
    }

    private var optimizeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Optimize spends")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Suggestions from your last 30–60 days of mail-synced spends.")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            ForEach(tips) { tip in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(severityColor(tip.severity))
                            .frame(width: 8, height: 8)
                        Text(tip.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    Text(tip.detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var billsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Credit card bills")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Detected from Gmail bill / due reminders.")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            ForEach(upcomingBills.prefix(5)) { bill in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(bill.issuer + (bill.cardLast4.isEmpty ? "" : " · ••\(bill.cardLast4)"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        if let due = bill.dueDate {
                            Text("Due \(due.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(dueColor(due))
                        } else {
                            Text("Due date not found — check mail")
                                .font(.caption)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(bill.totalDue.inrString)
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        Button(bill.isPaid ? "Paid" : "Mark paid") {
                            bill.isPaid.toggle()
                            bill.updatedAt = .now
                            Task {
                                await BillDueNotificationService.refresh(
                                    bills: Array(bills),
                                    enabled: settings.billDueNotificationsEnabled
                                )
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                    }
                }
                .padding(12)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func totalChip(title: String, value: Double) -> some View {
        totalChip(title: title, valueLabel: value.inrString)
    }

    private func totalChip(title: String, valueLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(valueLabel)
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
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Daily spend")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text("Last \(dayRange.rawValue) days")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                dayRangePicker
            }

            Chart(daily) { item in
                AreaMark(
                    x: .value("Day", item.date, unit: .day),
                    y: .value("Amount", item.total)
                )
                .foregroundStyle(Theme.accent.opacity(0.22).gradient)
                .interpolationMethod(.catmullRom)

                LineMark(
                    x: .value("Day", item.date, unit: .day),
                    y: .value("Amount", item.total)
                )
                .foregroundStyle(Theme.accent)
                .interpolationMethod(.catmullRom)
                .lineStyle(StrokeStyle(lineWidth: 2.5))

                PointMark(
                    x: .value("Day", item.date, unit: .day),
                    y: .value("Amount", item.total)
                )
                .foregroundStyle(Theme.accent)
                .symbolSize(item.total > 0 ? 28 : 0)
            }
            .frame(height: 200)
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: dayRange == .seven ? 1 : (dayRange == .thirty ? 5 : 14))) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(shortINR(amount))
                                .font(.caption2)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var dayRangePicker: some View {
        HStack(spacing: 4) {
            ForEach(InsightsDayRange.allCases) { item in
                Button {
                    dayRange = item
                } label: {
                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            dayRange == item ? Theme.accent.opacity(0.18) : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(dayRange == item ? Theme.accent : Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var monthCompareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This month vs last")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            Chart(months) { item in
                BarMark(
                    x: .value("Month", item.label),
                    y: .value("Amount", item.total)
                )
                .foregroundStyle(item.id == "this" ? Theme.accent.gradient : Theme.muted.opacity(0.55).gradient)
                .cornerRadius(6)
            }
            .frame(height: 160)

            HStack {
                ForEach(months) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.label)
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                        Text(item.total.inrString)
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var weekdayCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weekday pattern")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Average spend by weekday (last 60 days)")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            Chart(weekdays) { item in
                BarMark(
                    x: .value("Day", item.label),
                    y: .value("Avg", item.average)
                )
                .foregroundStyle(Theme.accent.gradient)
                .cornerRadius(4)
            }
            .frame(height: 170)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(shortINR(amount))
                                .font(.caption2)
                        }
                    }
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
                        innerRadius: .ratio(0.58),
                        angularInset: 1.8
                    )
                    .cornerRadius(4)
                    .foregroundStyle(by: .value("Category", item.category.displayName))
                    .opacity(0.95)
                }
                .chartLegend(position: .bottom, alignment: .leading, spacing: 8)
                .frame(height: 230)

                VStack(spacing: 8) {
                    ForEach(Array(categories.enumerated()), id: \.element.id) { index, item in
                        HStack {
                            Circle()
                                .fill(Theme.chartColor(at: index))
                                .frame(width: 8, height: 8)
                            Text(item.category.displayName)
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text(item.percent.percentString())
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(Theme.accent)
                            Text(item.total.inrString)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.muted)
                                .frame(minWidth: 72, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var categoryTrendCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Category trend")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Top categories by week (last 8 weeks)")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            if categoryTrends.isEmpty {
                Text("Not enough history for trends yet.")
                    .foregroundStyle(Theme.muted)
            } else {
                Chart(categoryTrends) { point in
                    LineMark(
                        x: .value("Week", point.weekStart, unit: .weekOfYear),
                        y: .value("Amount", point.total),
                        series: .value("Category", point.category.displayName)
                    )
                    .foregroundStyle(by: .value("Category", point.category.displayName))
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
                .frame(height: 220)
                .chartLegend(position: .bottom, alignment: .leading)
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var merchantChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Top merchants")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Share of last 30 days")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            if merchants.isEmpty {
                Text("No merchant data yet.")
                    .foregroundStyle(Theme.muted)
            } else {
                Chart(merchants) { item in
                    BarMark(
                        x: .value("Amount", item.total),
                        y: .value("Merchant", item.merchant)
                    )
                    .foregroundStyle(Theme.accent.gradient)
                    .cornerRadius(4)
                    .annotation(position: .trailing, alignment: .leading, spacing: 6) {
                        Text(item.percent.percentString())
                            .font(.caption2.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .frame(height: CGFloat(max(180, merchants.count * 36)))
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(shortINR(amount))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                    }
                }

                ForEach(merchants.prefix(5)) { item in
                    HStack {
                        Text(item.merchant)
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Spacer()
                        Text("\(item.count)×")
                            .font(.caption)
                            .foregroundStyle(Theme.muted)
                        Text(item.total.inrString)
                            .font(.body.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var channelChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("By payment channel")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            if channels.isEmpty {
                Text("No channel data yet.")
                    .foregroundStyle(Theme.muted)
            } else {
                Chart(channels) { item in
                    BarMark(
                        x: .value("Channel", item.channel.displayName),
                        y: .value("Amount", item.total)
                    )
                    .foregroundStyle(by: .value("Channel", item.channel.displayName))
                    .cornerRadius(6)
                }
                .chartLegend(.hidden)
                .frame(height: 180)

                ForEach(channels) { item in
                    HStack {
                        Text(item.channel.displayName)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Text(item.percent.percentString())
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Theme.accent)
                        Text(item.total.inrString)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.muted)
                    }
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func shortINR(_ value: Double) -> String {
        if value >= 100_000 {
            return String(format: "₹%.1fL", value / 100_000)
        }
        if value >= 1_000 {
            return String(format: "₹%.1fK", value / 1_000)
        }
        return "₹\(Int(value))"
    }

    private func severityColor(_ severity: SpendOptimizationTip.Severity) -> Color {
        switch severity {
        case .high: return Theme.danger
        case .medium: return Color(red: 0.85, green: 0.55, blue: 0.20)
        case .low: return Theme.accent
        }
    }

    private func dueColor(_ due: Date) -> Color {
        let days = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: .now),
            to: Calendar.current.startOfDay(for: due)
        ).day ?? 99
        if days <= 1 { return Theme.danger }
        if days <= 3 { return Color(red: 0.85, green: 0.55, blue: 0.20) }
        return Theme.muted
    }
}
