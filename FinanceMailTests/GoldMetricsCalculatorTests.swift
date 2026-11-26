import XCTest
@testable import FinanceMail

final class GoldMetricsCalculatorTests: XCTestCase {
    func testMovingAverageUsesTrailingWindow() {
        var history: [GoldHistoryPoint] = []
        let calendar = Calendar(identifier: .gregorian)
        var date = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1))!

        for day in 0..<220 {
            let price = day < 210 ? 100_000.0 : 90_000.0
            history.append(GoldHistoryPoint(date: date, inrPer10g24K: price))
            date = calendar.date(byAdding: .day, value: 1, to: date)!
        }

        let lastINR = history.last!.inrPer10g24K
        let spot = GoldSpotPrice(
            inrPer10g24K: lastINR,
            inrPer10g22K: lastINR * (22.0 / 24.0),
            changeTodayINRPer10g: -1_000,
            changeTodayPercent: -1.0,
            session: "AM",
            updatedAt: history.last!.date
        )

        let metrics = GoldMetricsCalculator.metrics(history: history, spot: spot)
        let expected200 = history.map(\.inrPer10g24K).suffix(200).reduce(0, +) / 200

        XCTAssertEqual(metrics.dma200!, expected200, accuracy: 0.01)
        XCTAssertNotNil(metrics.dma50)
        XCTAssertEqual(metrics.latest, lastINR, accuracy: 1.0)
        XCTAssertFalse(metrics.suggestions.isEmpty)
        XCTAssertNotNil(metrics.distanceFrom200DMAPercent)
        XCTAssertLessThan(metrics.distanceFrom200DMAPercent!, 0)
    }

    func testChartRangeFiltersPoints() {
        let calendar = Calendar(identifier: .gregorian)
        var date = calendar.date(from: DateComponents(year: 2025, month: 1, day: 1))!
        var history: [GoldHistoryPoint] = []
        for _ in 0..<120 {
            history.append(GoldHistoryPoint(date: date, inrPer10g24K: 95_000))
            date = calendar.date(byAdding: .day, value: 1, to: date)!
        }

        let month = GoldMetricsCalculator.chartPoints(history: history, range: .oneMonth)
        XCTAssertLessThanOrEqual(month.count, 32)
        XCTAssertGreaterThan(month.count, 20)
    }
}
