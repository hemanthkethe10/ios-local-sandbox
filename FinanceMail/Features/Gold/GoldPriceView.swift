import SwiftUI
import Charts

struct GoldPriceView: View {
    @EnvironmentObject private var gold: GoldPriceService
    @EnvironmentObject private var settings: AppSettings
    @StateObject private var news = GoldNewsService()
    @State private var range: GoldChartRange = .threeMonths
    @State private var showSettings = false

    private var jewelleryEstimate: JewelleryPriceEstimate? {
        guard let spot = gold.snapshot?.spot else { return nil }
        return JewelleryPriceCalculator.estimate(
            spot: spot,
            makingPercent: settings.jewelleryMakingPercent,
            cityLabel: settings.jewelleryCityPreset.title
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let snapshot = gold.snapshot {
                        headerCard(snapshot)
                        if settings.showJewelleryEstimate, let estimate = jewelleryEstimate {
                            jewelleryCard(estimate)
                        }
                        chartCard(snapshot)
                        metricsCard(snapshot.metrics)
                        suggestionsCard(snapshot.metrics.suggestions)
                        newsCard
                        attributionFooter(snapshot.attribution)
                    } else if gold.isLoading {
                        loadingCard
                    } else if let error = gold.lastError {
                        errorCard(error)
                    } else {
                        loadingCard
                    }
                }
                .padding(20)
            }
            .financeBackground()
            .navigationTitle("Gold")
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
            .refreshable {
                await refresh(force: true)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settings)
            }
            .task {
                await refresh(force: false)
            }
        }
    }

    // MARK: - Sections

    private func headerCard(_ snapshot: GoldMarketSnapshot) -> some View {
        let spot = snapshot.spot
        let up = spot.changeTodayPercent >= 0
        let changeColor = up ? Theme.accent : Theme.danger

        return VStack(alignment: .leading, spacing: 10) {
            Text("Est. India 24K · per gram")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            Text(spot.inrPerGram24K.inrString)
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            Text("\(spot.inrPer10g24K.inrString) / 10g · \(spot.session)")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)

            HStack(spacing: 8) {
                Image(systemName: up ? "arrow.up.right" : "arrow.down.right")
                Text("\(abs(spot.changeTodayINRPer10g).inrString)/10g (\(abs(spot.changeTodayPercent).percentString()))")
                    .monospacedDigit()
                Text("vs previous")
                    .foregroundStyle(Theme.muted)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(changeColor)

            HStack(spacing: 16) {
                labeledValue("22K / g", spot.inrPerGram22K.inrString)
                labeledValue("22K / 10g", spot.inrPer10g22K.inrString)
                labeledValue("24K / 10g", spot.inrPer10g24K.inrString)
            }
            .padding(.top, 4)

            Text("Spot + \(Int((AppConfig.indiaGoldImportDutyRate * 100).rounded()))% duty + \(Int((AppConfig.indiaGoldGSTRate * 100).rounded()))% GST · \(spot.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func jewelleryCard(_ estimate: JewelleryPriceEstimate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Est. jewellery (\(estimate.cityLabel))")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Landed bullion + \(estimate.makingPercent.percentString(fractionDigits: 0)) making + \(estimate.gstPercent.percentString(fractionDigits: 0)) GST — not a store quote.")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            HStack(spacing: 12) {
                jewelleryPill(title: "22K / g", value: estimate.totalPerGram22K.inrString)
                jewelleryPill(title: "24K / g", value: estimate.totalPerGram24K.inrString)
            }
            HStack(spacing: 12) {
                jewelleryPill(title: "22K / 10g", value: estimate.totalPer10g22K.inrString)
                jewelleryPill(title: "24K / 10g", value: estimate.totalPer10g24K.inrString)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("24K / g breakdown")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("Base \(estimate.basePerGram24K.inrString) · Making \(estimate.makingPerGram24K.inrString) · GST \(estimate.gstPerGram24K.inrString)")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func jewelleryPill(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var newsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Gold news")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Live headlines related to gold in India.")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            if news.isLoading && news.items.isEmpty {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            } else if let error = news.lastError, news.items.isEmpty {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            } else {
                ForEach(news.items) { item in
                    Link(destination: item.url) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.ink)
                                .multilineTextAlignment(.leading)
                            HStack {
                                Text(item.source)
                                if let published = item.publishedAt {
                                    Text("·")
                                    Text(published.formatted(date: .abbreviated, time: .omitted))
                                }
                            }
                            .font(.caption2)
                            .foregroundStyle(Theme.muted)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func chartCard(_ snapshot: GoldMarketSnapshot) -> some View {
        let points = GoldMetricsCalculator.chartPoints(history: snapshot.history, range: range)
        let dma200 = GoldMetricsCalculator.movingAverageSeries(history: snapshot.history, window: 200)
            .filter { point in
                guard let first = points.first else { return false }
                return point.date >= first.date
            }
        let up = snapshot.spot.changeTodayPercent >= 0
        let lineColor = up ? Theme.accent : Theme.danger

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Price")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                rangePicker
            }

            Text("India 24K / 10g (IBJA history · live spot overlaid)")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            if points.isEmpty {
                Text("Not enough history for this range.")
                    .foregroundStyle(Theme.muted)
                    .frame(height: 220, alignment: .center)
            } else {
                Chart {
                    ForEach(points) { point in
                        AreaMark(
                            x: .value("Day", point.date),
                            y: .value("INR", point.inrPer10g24K),
                            series: .value("Series", "Price")
                        )
                        .foregroundStyle(lineColor.opacity(0.18).gradient)
                        .interpolationMethod(.catmullRom)

                        LineMark(
                            x: .value("Day", point.date),
                            y: .value("INR", point.inrPer10g24K),
                            series: .value("Series", "Price")
                        )
                        .foregroundStyle(lineColor)
                        .interpolationMethod(.catmullRom)
                        .lineStyle(StrokeStyle(lineWidth: 2.4))
                    }

                    ForEach(dma200) { point in
                        LineMark(
                            x: .value("Day", point.date),
                            y: .value("INR", point.inrPer10g24K),
                            series: .value("Series", "200 DMA")
                        )
                        .foregroundStyle(Theme.muted.opacity(0.85))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .interpolationMethod(.linear)
                    }
                }
                .chartForegroundStyleScale([
                    "Price": lineColor,
                    "200 DMA": Theme.muted.opacity(0.85)
                ])
                .chartLegend(.hidden)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(shortINR(amount))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 220)

                HStack(spacing: 14) {
                    legendDot(color: lineColor, label: "Price")
                    legendDot(color: Theme.muted, label: "200 DMA", dashed: true)
                }
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var rangePicker: some View {
        HStack(spacing: 4) {
            ForEach(GoldChartRange.allCases) { item in
                Button {
                    range = item
                } label: {
                    Text(item.title)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            range == item ? Theme.accent.opacity(0.18) : Color.clear,
                            in: Capsule()
                        )
                        .foregroundStyle(range == item ? Theme.accent : Theme.muted)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func metricsCard(_ metrics: GoldMetrics) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Metrics")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                metricChip("200 DMA", metrics.dma200?.inrString ?? "—")
                metricChip("50 DMA", metrics.dma50?.inrString ?? "—")
                metricChip(
                    "vs 200 DMA",
                    metrics.distanceFrom200DMAPercent.map { signedPercent($0) } ?? "—"
                )
                metricChip(
                    "1W change",
                    metrics.weekChangePercent.map { signedPercent($0) } ?? "—"
                )
                metricChip("52W high", metrics.week52High.inrString)
                metricChip("52W low", metrics.week52Low.inrString)
                metricChip(
                    "1M change",
                    metrics.monthChangePercent.map { signedPercent($0) } ?? "—"
                )
                metricChip("Day change", signedPercent(metrics.dayChangePercent))
            }
        }
        .padding(16)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func suggestionsCard(_ suggestions: [GoldSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Suggestions")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text("Based on price vs historic averages — not investment advice.")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            ForEach(suggestions) { item in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(toneColor(item.tone))
                            .frame(width: 8, height: 8)
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                    }
                    Text(item.detail)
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

    private func attributionFooter(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var loadingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Loading live gold price…")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(40)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Couldn't load gold prices")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            Button("Try again") {
                Task { await refresh(force: true) }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Helpers

    private func refresh(force: Bool) async {
        async let price: Void = gold.refresh(force: force)
        async let headlines: Void = news.refresh(force: force)
        _ = await (price, headlines)
        // #region agent log
        AgentDebugLog.log(
            "Gold refresh finished",
            hypothesisId: "H2",
            location: "GoldPriceView.swift:refresh",
            data: [
                "force": force,
                "hasSnapshot": gold.snapshot != nil,
                "goldError": gold.lastError ?? "",
                "showJewellery": settings.showJewelleryEstimate,
                "hasJewelleryEstimate": jewelleryEstimate != nil,
                "makingPercent": settings.jewelleryMakingPercent,
                "newsCount": news.items.count,
                "newsError": news.lastError ?? "",
                "newsLoading": news.isLoading
            ]
        )
        // #endregion
        if let snapshot = gold.snapshot {
            await GoldPriceNotificationService.notifyIfRateChanged(
                snapshot: snapshot,
                enabled: settings.goldNotificationsEnabled
            )
        }
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metricChip(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(Theme.ink)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func legendDot(color: Color, label: String, dashed: Bool = false) -> some View {
        HStack(spacing: 6) {
            if dashed {
                Capsule()
                    .stroke(color, style: StrokeStyle(lineWidth: 2, dash: [3, 2]))
                    .frame(width: 14, height: 2)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(label)
        }
    }

    private func toneColor(_ tone: GoldSuggestion.Tone) -> Color {
        switch tone {
        case .bullish: return Theme.accent
        case .bearish: return Theme.danger
        case .caution: return Color(red: 0.85, green: 0.55, blue: 0.20)
        case .neutral: return Theme.muted
        }
    }

    private func signedPercent(_ value: Double) -> String {
        let sign = value > 0 ? "+" : ""
        return "\(sign)\(value.percentString())"
    }

    private func shortINR(_ value: Double) -> String {
        if value >= 100_000 {
            return String(format: "₹%.1fL", value / 100_000)
        }
        if value >= 1_000 {
            return String(format: "₹%.0fK", value / 1_000)
        }
        return "₹\(Int(value))"
    }
}
