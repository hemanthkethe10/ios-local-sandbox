import Foundation

/// High-level mail classification before spend extraction.
enum MailKind: String {
    case spend
    case credit
    case reminder
    case otp
    case statement
    case other

    var shouldCreateSpend: Bool { self == .spend }
}

enum MailKindClassifier {
    struct Signals {
        let subject: String
        let body: String
        let from: String

        var combined: String { "\(subject)\n\(body)\n\(from)".lowercased() }
        var subjectLower: String { subject.lowercased() }
    }

    static func classify(subject: String, body: String, from: String = "") -> MailKind {
        let signals = Signals(subject: subject, body: body, from: from)
        let text = signals.combined
        let subject = signals.subjectLower

        if matches(otpHints, in: text) || matches(otpHints, in: subject) {
            return .otp
        }

        // Reminder / due / bill payment prompts are not spends.
        if looksLikeReminder(subject: subject, text: text) {
            return .reminder
        }

        if looksLikeStatement(subject: subject, text: text) {
            return .statement
        }

        // Pure credit / inflow mails.
        if looksLikeCredit(subject: subject, text: text) {
            return .credit
        }

        if looksLikeSpend(subject: subject, text: text) {
            return .spend
        }

        return .other
    }

    // MARK: - Rules

    private static let otpHints = [
        "otp", "one time password", "verification code", "do not share", "password is"
    ]

    private static let reminderHints = [
        "payment reminder", "bill reminder", "payment due", "amount due", "min due",
        "minimum amount due", "minimum due", "total amount due", "total due",
        "outstanding", "overdue", "pay by", "due date", "due on",
        "credit card bill", "card bill", "bill payment reminder", "emi due",
        "autopay reminder", "auto-pay reminder", "please pay", "make payment",
        "payment is due", "bill is due", "last date to pay"
    ]

    private static let statementHints = [
        "account statement", "e-statement", "estatement", "monthly statement",
        "statement is ready", "statement generated", "your statement"
    ]

    private static let creditHints = [
        "has been credited", "is credited", "credited with", "credited to",
        "amount credited", "received from", "deposit of", "deposited",
        "refund credited", "cashback credited", "salary credited",
        "money received", "neft credit", "imps credit", "upi credit"
    ]

    private static let spendHints = [
        "debited", "has been debited", "spent on", "spent using",
        "paid to", "paid rs", "paid inr", "purchase of", "purchased at",
        "withdrawn", "txn of", "transaction of", "upi txn", "successful payment to"
    ]

    private static func looksLikeReminder(subject: String, text: String) -> Bool {
        if matches(reminderHints, in: subject) || matches(reminderHints, in: text) {
            // "bill paid" / "payment done" can contain "payment" but are spends if debit words exist.
            let strongSpend = matches(["debited", "spent on", "paid to", "purchase of"], in: text)
            if strongSpend && !(subject.contains("due") || subject.contains("reminder") || subject.contains("outstanding")) {
                return false
            }
            return true
        }
        // Subject-only due/reminder patterns.
        if subject.contains("due") && (subject.contains("bill") || subject.contains("payment") || subject.contains("card")) {
            return true
        }
        return false
    }

    private static func looksLikeStatement(subject: String, text: String) -> Bool {
        matches(statementHints, in: subject) || matches(statementHints, in: text)
    }

    private static func looksLikeCredit(subject: String, text: String) -> Bool {
        let hasCredit = matches(creditHints, in: text) || subject.contains("credited") || subject.contains("received")
        let hasSpend = matches(spendHints, in: text)
        // Credit card spend alerts often say "spent on your credit card" — keep those as spends.
        if subject.contains("spent") || text.contains("spent on") || text.contains("has been debited") {
            return false
        }
        return hasCredit && !hasSpend
    }

    private static func looksLikeSpend(subject: String, text: String) -> Bool {
        if matches(spendHints, in: subject) || matches(spendHints, in: text) {
            return true
        }
        // Common UPI/card alert phrasing.
        if text.contains("upi") && (text.contains("debited") || text.contains("paid")) {
            return true
        }
        return false
    }

    private static func matches(_ hints: [String], in text: String) -> Bool {
        hints.contains { text.contains($0) }
    }
}
