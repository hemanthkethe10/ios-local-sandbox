import Foundation

struct ParsedCreditCardBill: Equatable, Sendable {
    let issuer: String
    let cardLast4: String
    let totalDue: Double
    let minDue: Double
    let dueDate: Date?
    let needsReview: Bool
}

enum CreditCardBillParser {
    static func parse(message: GmailMessageDetail) -> ParsedCreditCardBill? {
        let body = EmailContentCleaner.clean(message.plainBody)
        let text = [message.subject, message.snippet, body]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let lower = text.lowercased()

        guard looksLikeBill(lower) else { return nil }

        let totalDue = extractAmount(
            from: text,
            preferredLabels: [
                "total amount due", "total due", "amount due", "total outstanding",
                "outstanding amount", "payment due", "bill amount", "total amount"
            ]
        )
        guard let totalDue, totalDue > 0 else { return nil }

        let minDue = extractAmount(
            from: text,
            preferredLabels: [
                "minimum amount due", "min amount due", "minimum due", "min due", "mad"
            ]
        ) ?? 0

        let dueDate = extractDueDate(from: text) ?? extractDueDate(from: message.subject)
        let cardLast4 = extractCardLast4(from: text)
        let issuer = extractIssuer(from: message.from, subject: message.subject, body: text)

        return ParsedCreditCardBill(
            issuer: issuer,
            cardLast4: cardLast4,
            totalDue: totalDue,
            minDue: minDue,
            dueDate: dueDate,
            needsReview: dueDate == nil
        )
    }

    private static func looksLikeBill(_ lower: String) -> Bool {
        let hints = [
            "credit card bill", "card bill", "payment due", "amount due", "bill due",
            "minimum due", "min due", "total amount due", "outstanding", "due date",
            "statement ready", "pay by", "payment reminder"
        ]
        return hints.contains { lower.contains($0) }
    }

    private static func extractAmount(from text: String, preferredLabels: [String]) -> Double? {
        let lower = text.lowercased()
        for label in preferredLabels {
            guard let range = lower.range(of: label) else { continue }
            let tail = String(text[range.upperBound...].prefix(80))
            if let amount = firstAmount(in: tail) {
                return amount
            }
        }
        // Fallback: first INR amount in the body that isn't tiny (OTP-like).
        let amounts = allAmounts(in: text).filter { $0 >= 100 }
        return amounts.max()
    }

    private static func firstAmount(in text: String) -> Double? {
        allAmounts(in: text).first
    }

    private static func allAmounts(in text: String) -> [Double] {
        let pattern = #"(?:(?:rs\.?|inr|₹)\s*)(\d{1,3}(?:,\d{2,3})*(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return []
        }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { match in
            guard match.numberOfRanges > 1 else { return nil }
            let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: ",", with: "")
            return Double(raw)
        }
    }

    private static func extractDueDate(from text: String) -> Date? {
        let patterns = [
            #"(?:due\s*(?:date|on|by)?|pay\s*by|payment\s*due\s*(?:date|on|by)?)\s*[:\-]?\s*(\d{1,2}[\/\-\s]\d{1,2}[\/\-\s]\d{2,4})"#,
            #"(?:due\s*(?:date|on|by)?|pay\s*by)\s*[:\-]?\s*(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{2,4})"#,
            #"(?:due\s*(?:date|on|by)?|pay\s*by)\s*[:\-]?\s*([A-Za-z]{3,9}\s+\d{1,2},?\s+\d{2,4})"#
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
                continue
            }
            let ns = text as NSString
            guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges > 1 else { continue }
            let raw = ns.substring(with: match.range(at: 1))
                .replacingOccurrences(of: "-", with: "/")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let date = parseDateString(raw) {
                return date
            }
        }
        return nil
    }

    private static func parseDateString(_ raw: String) -> Date? {
        let formatters: [DateFormatter] = {
            let templates = ["dd/MM/yyyy", "dd/MM/yy", "d/M/yyyy", "d/M/yy", "dd MMM yyyy", "d MMM yyyy", "MMM d yyyy", "MMM d, yyyy"]
            return templates.map { template in
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_IN")
                f.timeZone = TimeZone(identifier: "Asia/Kolkata")
                f.dateFormat = template
                return f
            }
        }()
        for formatter in formatters {
            if let date = formatter.date(from: raw) {
                return Calendar.current.startOfDay(for: date)
            }
        }
        return nil
    }

    private static func extractCardLast4(from text: String) -> String {
        let pattern = #"(?:card|xx|ending|ends?\s*with|XXXX|X{2,})\s*[Xx*\- ]*(\d{4})"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return ""
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else {
            return ""
        }
        return ns.substring(with: match.range(at: 1))
    }

    private static func extractIssuer(from fromHeader: String, subject: String, body: String) -> String {
        let known: [(String, String)] = [
            ("hdfc", "HDFC"), ("icici", "ICICI"), ("sbi", "SBI"), ("axis", "Axis"),
            ("amex", "Amex"), ("american express", "Amex"), ("citi", "Citi"),
            ("kotak", "Kotak"), ("yes bank", "Yes Bank"), ("indusind", "IndusInd"),
            ("rbl", "RBL"), ("hsbc", "HSBC"), ("standard chartered", "StanChart"),
            ("one card", "OneCard"), ("slice", "Slice"), ("amazon pay", "Amazon Pay")
        ]
        let hay = "\(fromHeader) \(subject) \(body)".lowercased()
        for (needle, label) in known where hay.contains(needle) {
            return label
        }

        if let email = fromHeader.split(separator: "<").last?.split(separator: ">").first,
           let domain = email.split(separator: "@").last?.split(separator: ".").first {
            let name = String(domain)
            return name.prefix(1).uppercased() + name.dropFirst().lowercased()
        }
        return "Credit Card"
    }
}
