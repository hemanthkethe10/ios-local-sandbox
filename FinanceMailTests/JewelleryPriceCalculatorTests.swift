import XCTest
@testable import FinanceMail

final class JewelleryPriceCalculatorTests: XCTestCase {
    func testEstimateAddsMakingAndGST() {
        // Landed spot already includes 3% GST; jewellery strips it then re-applies on gold + making.
        let preGSTPer10g = 100_000.0
        let spot = GoldSpotPrice(
            inrPer10g24K: preGSTPer10g * 1.03,
            inrPer10g22K: 90_000 * 1.03,
            changeTodayINRPer10g: 0,
            changeTodayPercent: 0,
            session: "Live",
            updatedAt: .now
        )
        let estimate = JewelleryPriceCalculator.estimate(
            spot: spot,
            makingPercent: 10,
            cityLabel: "Test"
        )
        // base 10000/g, making 1000, subtotal 11000, gst 3% = 330, total 11330
        XCTAssertEqual(estimate.basePerGram24K, 10_000, accuracy: 0.01)
        XCTAssertEqual(estimate.makingPerGram24K, 1_000, accuracy: 0.01)
        XCTAssertEqual(estimate.gstPerGram24K, 330, accuracy: 0.01)
        XCTAssertEqual(estimate.totalPerGram24K, 11_330, accuracy: 0.01)
    }

    func testLandedCostFromSpotTroyOunce() {
        // 31_103.5 INR / troy oz → 1_000 INR/g international spot
        let spot = IndianGoldLandedCostCalculator.estimate(
            xauINRPerTroyOunce: 31_103.5,
            changeINRPerTroyOunce: -311.035,
            changePercent: -1.0,
            dutyRate: 0.15,
            gstRate: 0.03,
            updatedAt: .now
        )
        // 1000 * 1.15 * 1.03 = 1184.5 /g → 11_845 /10g
        XCTAssertEqual(spot.inrPerGram24K, 1_184.5, accuracy: 0.01)
        XCTAssertEqual(spot.inrPer10g24K, 11_845, accuracy: 0.1)
        XCTAssertEqual(spot.inrPerGram22K, 1_184.5 * (22.0 / 24.0), accuracy: 0.01)
        XCTAssertEqual(spot.changeTodayPercent, -1.0, accuracy: 0.001)
        // change: -10 INR/g international → -10 * 1.15 * 1.03 = -11.845 /g → -118.45 /10g
        XCTAssertEqual(spot.changeTodayINRPer10g, -118.45, accuracy: 0.01)
    }
}

final class CreditCardBillParserTests: XCTestCase {
    func testParsesDueDateAndTotal() {
        let body = """
        Dear Customer, your HDFC Bank credit card bill is ready.
        Total Amount Due: Rs. 12,450.50
        Minimum Amount Due: Rs. 1,200.00
        Due Date: 15/12/2026
        Card ending 4321
        """
        let message = GmailMessageDetail(
            id: "m1",
            subject: "HDFC Credit Card Bill - Payment Due",
            snippet: "Total Amount Due Rs. 12450",
            from: "alerts@hdfcbank.net",
            internalDate: .now,
            plainBody: body
        )
        let parsed = CreditCardBillParser.parse(message: message)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.issuer, "HDFC")
        XCTAssertEqual(parsed?.totalDue ?? 0, 12_450.50, accuracy: 0.01)
        XCTAssertEqual(parsed?.minDue ?? 0, 1_200, accuracy: 0.01)
        XCTAssertEqual(parsed?.cardLast4, "4321")
        XCTAssertNotNil(parsed?.dueDate)
    }
}
