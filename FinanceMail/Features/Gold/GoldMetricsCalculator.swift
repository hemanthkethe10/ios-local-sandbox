import Foundation

enum GoldMetricsCalculator {
    static func metrics(
        history: [GoldHistoryPoint],
        spot: GoldSpotPrice
    ) -> GoldMetrics {
        let sorted = history.sorted { $0.date < $1.date }
        let closes = sorted.map(\.inrPer10g24K)
        let latest = spot.inrPer10g24K

        let dma50 = movingAverage(closes, window: 50)
        let dma200 = movingAverage(closes, window: 200)

        let distanceFrom200: Double? = {
            guard let dma200, dma200 > 0 else { return nil }
            return ((latest - dma200) / dma200) * 100
        }()

        let yearPoints = points(inLastDays: 365, from: sorted)
        let week52High = yearPoints.map(\.inrPer10g24K).max() ?? latest
        let week52Low = yearPoints.map(\.inrPer10g24K).min() ?? latest

        let weekChange = percentChange(lookingBackDays: 7, in: sorted, latest: latest)
        let monthChange = percentChange(lookingBackDays: 30, in: sorted, latest: latest)

        let suggestions = buildSuggestions(
            latest: latest,
            dma50: dma50,
            dma200: dma200,
            distanceFrom200: distanceFrom200,
            week52High: week52High,
            week52Low: week52Low,
            dayChangePercent: spot.changeTodayPercent,
            weekChangePercent: weekChange
        )

        return GoldMetrics(
            latest: latest,
            dma50: dma50,
            dma200: dma200,
            distanceFrom200DMAPercent: distanceFrom200,
            week52High: week52High,
            week52Low: week52Low,
            dayChangePercent: spot.changeTodayPercent,
            weekChangePercent: weekChange,
            monthChangePercent: monthChange,
            suggestions: suggestions
        )
    }

    static func chartPoints(
        history: [GoldHistoryPoint],
        range: GoldChartRange
    ) -> [GoldHistoryPoint] {
        let sorted = history.sorted { $0.date < $1.date }
        return points(inLastDays: range.dayCount, from: sorted)
    }

    static func movingAverageSeries(
        history: [GoldHistoryPoint],
        window: Int
    ) -> [GoldHistoryPoint] {
        let sorted = history.sorted { $0.date < $1.date }
        guard sorted.count >= window, window > 0 else { return [] }

        var result: [GoldHistoryPoint] = []
        var running = sorted.prefix(window).reduce(0.0) { $0 + $1.inrPer10g24K }

        for index in (window - 1)..<sorted.count {
            if index >= window {
                running += sorted[index].inrPer10g24K - sorted[index - window].inrPer10g24K
            }
            let average = running / Double(window)
            let point = sorted[index]
            result.append(
                GoldHistoryPoint(
                    date: point.date,
                    inrPer10g24K: average
                )
            )
        }
        return result
    }

    // MARK: - Private

    private static func movingAverage(_ values: [Double], window: Int) -> Double? {
        guard values.count >= window, window > 0 else { return nil }
        let slice = values.suffix(window)
        return slice.reduce(0, +) / Double(window)
    }

    private static func points(inLastDays days: Int, from sorted: [GoldHistoryPoint]) -> [GoldHistoryPoint] {
        guard let last = sorted.last else { return [] }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: last.date) ?? last.date
        return sorted.filter { $0.date >= start }
    }

    private static func percentChange(
        lookingBackDays days: Int,
        in sorted: [GoldHistoryPoint],
        latest: Double
    ) -> Double? {
        guard let last = sorted.last else { return nil }
        let target = Calendar.current.date(byAdding: .day, value: -days, to: last.date) ?? last.date
        guard let past = sorted.last(where: { $0.date <= target }) ?? sorted.first,
              past.inrPer10g24K > 0 else {
            return nil
        }
        return ((latest - past.inrPer10g24K) / past.inrPer10g24K) * 100
    }

    private static func buildSuggestions(
        latest: Double,
        dma50: Double?,
        dma200: Double?,
        distanceFrom200: Double?,
        week52High: Double,
        week52Low: Double,
        dayChangePercent: Double,
        weekChangePercent: Double?
    ) -> [GoldSuggestion] {
        var items: [GoldSuggestion] = []

        if let dma200, let distanceFrom200 {
            if distanceFrom200 <= -3 {
                items.append(
                    GoldSuggestion(
                        id: "below-200dma",
                        title: "Below 200-day average",
                        detail: "Gold is \(abs(distanceFrom200).percentString()) under the 200 DMA (\(dma200.inrString)/10g). Historically this zone often attracts longer-term buyers.",
                        tone: .bullish
                    )
                )
            } else if distanceFrom200 >= 8 {
                items.append(
                    GoldSuggestion(
                        id: "extended-200dma",
                        title: "Extended above 200 DMA",
                        detail: "Price sits \(distanceFrom200.percentString()) above the 200 DMA. Momentum is strong, but pullbacks are more common after large extensions.",
                        tone: .caution
                    )
                )
            } else if distanceFrom200 >= 0 {
                items.append(
                    GoldSuggestion(
                        id: "above-200dma",
                        title: "Holding above 200 DMA",
                        detail: "Trading \(distanceFrom200.percentString()) above the long-term average — a constructive bias while price stays over \(dma200.inrString)/10g.",
                        tone: .bullish
                    )
                )
            } else {
                items.append(
                    GoldSuggestion(
                        id: "near-200dma",
                        title: "Near the 200 DMA",
                        detail: "Price is close to the 200-day average (\(dma200.inrString)/10g). Watch whether it reclaims or slips further for the next directional cue.",
                        tone: .neutral
                    )
                )
            }
        } else {
            items.append(
                GoldSuggestion(
                    id: "need-history",
                    title: "Building history",
                    detail: "Need about 200 trading days of closes before the 200 DMA suggestion is available.",
                    tone: .neutral
                )
            )
        }

        if let dma50, let dma200 {
            if dma50 > dma200 && latest > dma50 {
                items.append(
                    GoldSuggestion(
                        id: "golden-bias",
                        title: "Uptrend structure",
                        detail: "50 DMA is above the 200 DMA and price holds over both — classic medium-term uptrend conditions.",
                        tone: .bullish
                    )
                )
            } else if dma50 < dma200 && latest < dma50 {
                items.append(
                    GoldSuggestion(
                        id: "downtrend-bias",
                        title: "Soft trend structure",
                        detail: "50 DMA sits under the 200 DMA with price below the short average — favour patience or staggered buys over chasing.",
                        tone: .bearish
                    )
                )
            }
        }

        if week52High > 0 {
            let fromHigh = ((latest - week52High) / week52High) * 100
            if fromHigh <= -10 {
                items.append(
                    GoldSuggestion(
                        id: "off-highs",
                        title: "Well off 52-week high",
                        detail: "About \(abs(fromHigh).percentString()) below the yearly peak (\(week52High.inrString)/10g). Useful context if you dollar-cost average.",
                        tone: .neutral
                    )
                )
            } else if fromHigh >= -2 {
                items.append(
                    GoldSuggestion(
                        id: "near-highs",
                        title: "Near 52-week high",
                        detail: "Price is testing yearly highs around \(week52High.inrString)/10g. Strength is clear; size new buys carefully.",
                        tone: .caution
                    )
                )
            }
        }

        if week52Low > 0 {
            let fromLow = ((latest - week52Low) / week52Low) * 100
            if fromLow <= 5 {
                items.append(
                    GoldSuggestion(
                        id: "near-lows",
                        title: "Near 52-week low",
                        detail: "Trading close to the yearly floor (\(week52Low.inrString)/10g). High-conviction long-term buyers often accumulate here.",
                        tone: .bullish
                    )
                )
            }
        }

        if abs(dayChangePercent) >= 1.5 {
            items.append(
                GoldSuggestion(
                    id: "volatile-day",
                    title: dayChangePercent >= 0 ? "Strong daily bounce" : "Sharp daily drop",
                    detail: "Today moved \(abs(dayChangePercent).percentString()). Wide single-day swings are normal in gold — avoid reacting to one print alone.",
                    tone: .caution
                )
            )
        } else if let weekChangePercent, abs(weekChangePercent) >= 3 {
            items.append(
                GoldSuggestion(
                    id: "weekly-move",
                    title: weekChangePercent >= 0 ? "Firm week" : "Soft week",
                    detail: "About \(abs(weekChangePercent).percentString()) over the last 7 days. Align any buy/sell with your horizon, not just the weekly tape.",
                    tone: .neutral
                )
            )
        }

        return Array(items.prefix(4))
    }
}
