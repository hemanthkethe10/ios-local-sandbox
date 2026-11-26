import Foundation

struct GoldSpotPrice: Equatable, Sendable {
    /// Estimated India 24K rate per 10 grams in INR (spot + duty + GST).
    let inrPer10g24K: Double
    /// Estimated India 22K rate per 10 grams in INR (spot + duty + GST).
    let inrPer10g22K: Double
    let changeTodayINRPer10g: Double
    let changeTodayPercent: Double
    let session: String
    let updatedAt: Date

    var inrPerGram24K: Double { inrPer10g24K / 10.0 }
    var inrPerGram22K: Double { inrPer10g22K / 10.0 }

    /// Bullion base before the GST already baked into the landed estimate.
    var bullionPreGSTPerGram24K: Double {
        inrPerGram24K / (1.0 + AppConfig.indiaGoldGSTRate)
    }

    var bullionPreGSTPerGram22K: Double {
        inrPerGram22K / (1.0 + AppConfig.indiaGoldGSTRate)
    }
}

/// Approach A: international spot → India landed cost (customs duty + GST).
enum IndianGoldLandedCostCalculator {
    static let troyOunceToGrams = 31.1035

    static func estimate(
        xauINRPerTroyOunce: Double,
        changeINRPerTroyOunce: Double,
        changePercent: Double,
        dutyRate: Double = AppConfig.indiaGoldImportDutyRate,
        gstRate: Double = AppConfig.indiaGoldGSTRate,
        updatedAt: Date = .now
    ) -> GoldSpotPrice {
        let spotPerGram24K = xauINRPerTroyOunce / troyOunceToGrams
        let multiplier = (1.0 + dutyRate) * (1.0 + gstRate)

        let estimated24KPerGram = spotPerGram24K * multiplier
        let estimated22KPerGram = estimated24KPerGram * (22.0 / 24.0)

        let changePerGram24K = (changeINRPerTroyOunce / troyOunceToGrams) * multiplier

        return GoldSpotPrice(
            inrPer10g24K: estimated24KPerGram * 10.0,
            inrPer10g22K: estimated22KPerGram * 10.0,
            changeTodayINRPer10g: changePerGram24K * 10.0,
            changeTodayPercent: changePercent,
            session: "Live",
            updatedAt: updatedAt
        )
    }
}

struct GoldHistoryPoint: Identifiable, Equatable, Sendable {
    let date: Date
    let inrPer10g24K: Double

    var id: Date { date }
}

enum GoldChartRange: String, CaseIterable, Identifiable {
    case oneMonth = "1M"
    case threeMonths = "3M"
    case sixMonths = "6M"
    case oneYear = "1Y"

    var id: String { rawValue }

    var title: String { rawValue }

    var dayCount: Int {
        switch self {
        case .oneMonth: return 30
        case .threeMonths: return 90
        case .sixMonths: return 180
        case .oneYear: return 365
        }
    }
}

struct GoldMetrics: Equatable, Sendable {
    let latest: Double
    let dma50: Double?
    let dma200: Double?
    let distanceFrom200DMAPercent: Double?
    let week52High: Double
    let week52Low: Double
    let dayChangePercent: Double
    let weekChangePercent: Double?
    let monthChangePercent: Double?
    let suggestions: [GoldSuggestion]
}

struct GoldSuggestion: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let tone: Tone

    enum Tone: String, Equatable, Sendable {
        case bullish
        case bearish
        case neutral
        case caution
    }
}

struct GoldMarketSnapshot: Equatable, Sendable {
    let spot: GoldSpotPrice
    let history: [GoldHistoryPoint]
    let metrics: GoldMetrics
    let attribution: String
}

/// Estimated jewellery ticket price from landed bullion + making % + GST.
struct JewelleryPriceEstimate: Equatable, Sendable {
    let makingPercent: Double
    let gstPercent: Double
    let cityLabel: String

    let basePerGram24K: Double
    let makingPerGram24K: Double
    let gstPerGram24K: Double
    let totalPerGram24K: Double

    let basePerGram22K: Double
    let makingPerGram22K: Double
    let gstPerGram22K: Double
    let totalPerGram22K: Double

    var totalPer10g24K: Double { totalPerGram24K * 10 }
    var totalPer10g22K: Double { totalPerGram22K * 10 }
}

enum JewelleryCityPreset: String, CaseIterable, Identifiable {
    case chennai
    case bangalore
    case mumbai
    case delhi
    case hyderabad
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chennai: return "Chennai"
        case .bangalore: return "Bengaluru"
        case .mumbai: return "Mumbai"
        case .delhi: return "Delhi"
        case .hyderabad: return "Hyderabad"
        case .custom: return "Custom"
        }
    }

    /// Typical making-charge midpoint used for estimates (not a store quote).
    var defaultMakingPercent: Double {
        switch self {
        case .chennai: return 12
        case .bangalore: return 10
        case .mumbai: return 14
        case .delhi: return 12
        case .hyderabad: return 11
        case .custom: return 12
        }
    }
}

enum JewelleryPriceCalculator {
    static let gstPercent = 3.0

    static func estimate(
        spot: GoldSpotPrice,
        makingPercent: Double,
        cityLabel: String
    ) -> JewelleryPriceEstimate {
        let making = max(0, makingPercent)
        // Spot already includes import GST; strip it so retail GST is applied once on gold + making.
        func line(basePerGram: Double) -> (making: Double, gst: Double, total: Double) {
            let makingAmt = basePerGram * (making / 100.0)
            let subtotal = basePerGram + makingAmt
            let gstAmt = subtotal * (gstPercent / 100.0)
            return (makingAmt, gstAmt, subtotal + gstAmt)
        }

        let base24 = spot.bullionPreGSTPerGram24K
        let base22 = spot.bullionPreGSTPerGram22K
        let g24 = line(basePerGram: base24)
        let g22 = line(basePerGram: base22)

        return JewelleryPriceEstimate(
            makingPercent: making,
            gstPercent: gstPercent,
            cityLabel: cityLabel,
            basePerGram24K: base24,
            makingPerGram24K: g24.making,
            gstPerGram24K: g24.gst,
            totalPerGram24K: g24.total,
            basePerGram22K: base22,
            makingPerGram22K: g22.making,
            gstPerGram22K: g22.gst,
            totalPerGram22K: g22.total
        )
    }
}

struct GoldNewsItem: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let source: String
    let publishedAt: Date?
    let url: URL
}
