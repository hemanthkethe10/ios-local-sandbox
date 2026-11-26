import Foundation

@MainActor
final class GoldPriceService: ObservableObject {
    @Published private(set) var snapshot: GoldMarketSnapshot?
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?
    @Published private(set) var lastRefreshedAt: Date?

    private let session: URLSession
    private let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Kolkata")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func refresh(force: Bool = false) async {
        if isLoading { return }
        if !force, let lastRefreshedAt, Date().timeIntervalSince(lastRefreshedAt) < 60, snapshot != nil {
            return
        }

        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            guard AppConfig.isGoldAPIConfigured else {
                throw GoldPriceError.missingAPIKey
            }

            async let spotDTO = fetchGoldAPISpot()
            async let historyPayload = fetchHistory()

            let (spotResponse, historyDTO) = try await (spotDTO, historyPayload)
            let updatedAt = Date(timeIntervalSince1970: TimeInterval(spotResponse.timestamp))
            let spot = IndianGoldLandedCostCalculator.estimate(
                xauINRPerTroyOunce: spotResponse.price,
                changeINRPerTroyOunce: spotResponse.change,
                changePercent: spotResponse.changePercent,
                updatedAt: updatedAt
            )

            // Prefer PM close when both sessions exist for a day (IBJA history for charts/DMA).
            var byDay: [String: HistoryRateDTO] = [:]
            for rate in historyDTO.data.rates {
                if let existing = byDay[rate.date] {
                    if existing.session == "AM", rate.session == "PM" {
                        byDay[rate.date] = rate
                    }
                } else {
                    byDay[rate.date] = rate
                }
            }

            var history = byDay.values.compactMap { rate -> GoldHistoryPoint? in
                guard let date = dayFormatter.date(from: rate.date) else { return nil }
                return GoldHistoryPoint(date: date, inrPer10g24K: rate.rupees)
            }
            .sorted { $0.date < $1.date }

            if let last = history.last, Calendar.current.isDate(last.date, inSameDayAs: spot.updatedAt) {
                history[history.count - 1] = GoldHistoryPoint(
                    date: spot.updatedAt,
                    inrPer10g24K: spot.inrPer10g24K
                )
            } else {
                history.append(
                    GoldHistoryPoint(date: spot.updatedAt, inrPer10g24K: spot.inrPer10g24K)
                )
            }

            let dutyPct = Int((AppConfig.indiaGoldImportDutyRate * 100).rounded())
            let gstPct = Int((AppConfig.indiaGoldGSTRate * 100).rounded())
            let attribution = "GoldAPI.io XAU/INR · India estimate (+\(dutyPct)% duty · +\(gstPct)% GST). History chart uses IBJA closes."
            let metrics = GoldMetricsCalculator.metrics(history: history, spot: spot)
            snapshot = GoldMarketSnapshot(
                spot: spot,
                history: history,
                metrics: metrics,
                attribution: attribution
            )
            lastRefreshedAt = .now
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: - Networking

    private func fetchGoldAPISpot() async throws -> GoldAPIPriceResponse {
        let url = URL(string: "https://www.goldapi.io/api/price/XAU/INR")!
        var request = URLRequest(url: url)
        request.setValue(AppConfig.goldAPIAccessToken, forHTTPHeaderField: "x-access-token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        try validate(response)
        return try JSONDecoder().decode(GoldAPIPriceResponse.self, from: data)
    }

    private func fetchHistory() async throws -> BullionHistoryResponse {
        var components = URLComponents(string: "https://api.dharun.dev/v1/bullion/history")!
        components.queryItems = [
            URLQueryItem(name: "metal", value: "gold"),
            URLQueryItem(name: "purity", value: "999"),
            URLQueryItem(name: "days", value: "3650")
        ]
        let (data, response) = try await session.data(from: components.url!)
        try validate(response)
        return try JSONDecoder().decode(BullionHistoryResponse.self, from: data)
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            throw GoldPriceError.httpStatus(http.statusCode)
        }
    }
}

enum GoldPriceError: LocalizedError {
    case missingAPIKey
    case httpStatus(Int)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "GoldAPI access token is missing. Set GOLDAPI_ACCESS_TOKEN in Config.xcconfig."
        case .httpStatus(let code):
            return "Gold price feed returned HTTP \(code)."
        }
    }
}

// MARK: - DTOs (GoldAPI.io)

private struct GoldAPIPriceResponse: Decodable {
    let timestamp: Int
    let price: Double
    let change: Double
    let changePercent: Double

    enum CodingKeys: String, CodingKey {
        case timestamp, price, change
        case changePercent = "change_percent"
    }
}

// MARK: - DTOs (api.dharun.dev — IBJA history)

private struct BullionHistoryResponse: Decodable {
    let data: BullionHistoryData
}

private struct BullionHistoryData: Decodable {
    let rates: [HistoryRateDTO]
}

private struct HistoryRateDTO: Decodable {
    let date: String
    let session: String
    let rupees: Double
}
