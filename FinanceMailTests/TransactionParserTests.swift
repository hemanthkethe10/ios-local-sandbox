import XCTest
@testable import FinanceMail

final class TransactionParserTests: XCTestCase {
    func testHDFCStyleUPIDebit() {
        let message = GmailMessageDetail(
            id: "1",
            subject: "You have done a UPI txn of Rs. 429.00",
            snippet: "Rs.429.00 debited from a/c **1234 to VPA swiggy@ybl",
            from: "alerts@hdfcbank.net",
            internalDate: .now,
            plainBody: "Rs.429.00 debited from a/c XX1234 on 18-11-24 to VPA swiggy@ybl (UPI Ref No 123456). Not you? Call 1800."
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertEqual(parsed?.amount, 429)
        XCTAssertEqual(parsed?.merchant.lowercased(), "swiggy")
        XCTAssertEqual(parsed?.channel, .upi)
        XCTAssertEqual(parsed?.mailKind, .spend)
    }

    func testICICITowardsMerchant() {
        let message = GmailMessageDetail(
            id: "2",
            subject: "ICICI Bank Account XX90 debited with INR 1,899.00",
            snippet: "",
            from: "alerts@icicibank.com",
            internalDate: .now,
            plainBody: "Dear Customer, Your ICICI Bank Account XX90 has been debited with INR 1,899.00 on 18-Nov-2025 towards AMAZON PAY. UPI."
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertEqual(parsed?.amount, 1899)
        XCTAssertEqual(parsed?.merchant, "Amazon")
    }

    func testAxisCardSpendIgnoresAvailableLimit() {
        let message = GmailMessageDetail(
            id: "3",
            subject: "INR 299.00 spent on Axis Bank Card",
            snippet: "INR 299.00 spent on Axis Bank Card XX1234 at NETFLIX on 18-11-2025",
            from: "alerts@axisbank.com",
            internalDate: .now,
            plainBody: "INR 299.00 spent on Axis Bank Card XX1234 at NETFLIX on 18-11-2025. Avl Limit INR 50,000.00"
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertEqual(parsed?.amount, 299)
        XCTAssertEqual(parsed?.merchant, "Netflix")
        XCTAssertEqual(parsed?.channel, .card)
        XCTAssertNotEqual(parsed?.amount, 50000)
    }

    func testSBIPurchase() {
        let message = GmailMessageDetail(
            id: "4",
            subject: "Transaction alert",
            snippet: "",
            from: "sbi@sbi.co.in",
            internalDate: .now,
            plainBody: "Thank you for using your SBI Debit Card XXXXXX1234 for a purchase of Rs 450.50 at UBER INDIA on 18Nov25."
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed!.amount, 450.50, accuracy: 0.01)
        XCTAssertEqual(parsed!.merchant, "Uber")
    }

    func testPhonePePaidTo() {
        let message = GmailMessageDetail(
            id: "5",
            subject: "Paid Rs.120 to Zomato",
            snippet: "Paid Rs.120 to Zomato using PhonePe",
            from: "noreply@phonepe.com",
            internalDate: .now,
            plainBody: "Paid Rs.120 to Zomato using PhonePe. UPI transaction ID ABC123."
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertEqual(parsed?.amount, 120)
        XCTAssertEqual(parsed?.merchant, "Zomato")
    }

    func testHTMLBodyIsParsedWithSwiftSoup() {
        let html = """
        <html><head><style>.x{color:red}</style></head>
        <body><div><p>Rs.75.00 debited from a/c XX11 to VPA rapido@oksbi on 18-11-25.</p></div></body></html>
        """
        let message = GmailMessageDetail(
            id: "6",
            subject: "UPI transaction",
            snippet: "",
            from: "alerts@bank.com",
            internalDate: .now,
            plainBody: html
        )
        let parsed = TransactionParser.parse(message: message)
        XCTAssertEqual(parsed?.amount, 75)
        XCTAssertEqual(parsed?.merchant, "Rapido")
    }

    func testCreditAlertSkipped() {
        let message = GmailMessageDetail(
            id: "7",
            subject: "INR 5000 credited",
            snippet: "INR 5000.00 has been credited to your account",
            from: "alerts@bank.com",
            internalDate: .now,
            plainBody: "INR 5000.00 has been credited to A/c XX1234 from SALARY."
        )
        XCTAssertNil(TransactionParser.parse(message: message))
        XCTAssertEqual(
            MailKindClassifier.classify(subject: message.subject, body: message.plainBody),
            .credit
        )
    }

    func testCreditCardBillReminderSkipped() {
        let message = GmailMessageDetail(
            id: "8",
            subject: "Credit Card Bill Payment Reminder - Total Amount Due INR 12,450.00",
            snippet: "Your payment is due on 25-Nov-2025",
            from: "alerts@hdfcbank.net",
            internalDate: .now,
            plainBody: "Dear Customer, Total Amount Due on your Credit Card XX1234 is INR 12,450.00. Minimum Amount Due INR 625.00. Please pay by 25-Nov-2025."
        )
        XCTAssertNil(TransactionParser.parse(message: message))
        XCTAssertEqual(
            MailKindClassifier.classify(subject: message.subject, body: message.plainBody),
            .reminder
        )
    }

    func testPaymentDueReminderSkipped() {
        let subject = "EMI payment due reminder"
        let body = "Your EMI amount due is Rs.8,500. Please pay before the due date to avoid late fees."
        XCTAssertEqual(MailKindClassifier.classify(subject: subject, body: body), .reminder)
        let message = GmailMessageDetail(
            id: "9",
            subject: subject,
            snippet: body,
            from: "noreply@bank.com",
            internalDate: .now,
            plainBody: body
        )
        XCTAssertNil(TransactionParser.parse(message: message))
    }

    func testOTPSkipped() {
        let subject = "OTP for transaction"
        let body = "Your OTP is 123456. Do not share with anyone."
        XCTAssertEqual(MailKindClassifier.classify(subject: subject, body: body), .otp)
    }
}
