import Foundation

struct ParsedSpend {
    var amount: Double
    var currency: String
    var merchant: String
    var category: SpendCategory
    var channel: PaymentChannel
    var date: Date
    var needsReview: Bool
    var mailKind: MailKind
}

enum TransactionParser {
    private static let noiseMerchants: Set<String> = [
        "account", "a/c", "ac", "bank", "card", "upi", "vpa", "ref", "reference",
        "customer", "dear", "info", "payment", "transaction", "txn", "india",
        "hdfc", "icici", "sbi", "axis", "kotak", "yes bank", "indusind", "bob",
        "phonepe", "google pay", "gpay", "paytm", "bhim", "not", "you", "call",
        "available", "balance", "debit", "credit", "inr", "rs", "towards", "using",
        "limit", "avl", "due", "minimum", "outstanding", "reminder", "statement"
    ]

    private static let merchantAliases: [String: String] = [
        "swiggy": "Swiggy",
        "zomato": "Zomato",
        "amazon": "Amazon",
        "amazon pay": "Amazon",
        "flipkart": "Flipkart",
        "uber": "Uber",
        "uber india": "Uber",
        "ola": "Ola",
        "rapido": "Rapido",
        "netflix": "Netflix",
        "spotify": "Spotify",
        "airtel": "Airtel",
        "jio": "Jio",
        "myntra": "Myntra",
        "blinkit": "Blinkit",
        "instamart": "Instamart",
        "phonepe": "PhonePe",
        "google pay": "Google Pay"
    ]

    static func parse(message: GmailMessageDetail) -> ParsedSpend? {
        let subject = EmailContentCleaner.clean(message.subject)
        let snippet = EmailContentCleaner.clean(message.snippet)
        let body = EmailContentCleaner.clean(message.plainBody)
        let from = EmailContentCleaner.clean(message.from)

        let primaryText = [subject, body, snippet].filter { !$0.isEmpty }.joined(separator: "\n")
        guard !primaryText.isEmpty else { return nil }

        let kind = MailKindClassifier.classify(subject: subject, body: primaryText, from: from)
        guard kind.shouldCreateSpend else { return nil }

        guard let amount = extractAmount(from: primaryText, preferring: subject) else { return nil }
        guard amount >= 1, amount <= 5_000_000 else { return nil }

        let channel = detectChannel(in: primaryText)
        let merchant = extractMerchant(from: primaryText, subject: subject) ?? "Unknown merchant"
        let category = categorize(merchant: merchant, text: primaryText)
        let needsReview = merchant == "Unknown merchant" || isWeakMerchant(merchant)

        return ParsedSpend(
            amount: (amount * 100).rounded() / 100,
            currency: "INR",
            merchant: merchant,
            category: category,
            channel: channel,
            date: message.internalDate,
            needsReview: needsReview,
            mailKind: kind
        )
    }

    /// Kept for callers that still strip HTML directly (GmailService).
    static func stripHTML(_ html: String) -> String {
        EmailContentCleaner.htmlToText(html)
    }

    // MARK: - Amount

    static func extractAmount(from text: String, preferring subject: String = "") -> Double? {
        let candidates = amountCandidates(in: text)
        if candidates.isEmpty { return nil }

        let subjectAmounts = Set(amountCandidates(in: subject).map(\.value))
        let ranked = candidates.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if subjectAmounts.contains(lhs.value) != subjectAmounts.contains(rhs.value) {
                return subjectAmounts.contains(lhs.value)
            }
            return lhs.value > rhs.value
        }
        return ranked.first?.value
    }

    private struct AmountCandidate {
        let value: Double
        let score: Int
    }

    private static func amountCandidates(in text: String) -> [AmountCandidate] {
        let patterns: [(String, Int)] = [
            (#"(?:INR|Rs\.?|₹)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)\s*(?:has\s+been\s+)?(?:debited|spent|paid|withdrawn)"#, 130),
            (#"(?:debited|spent|paid|withdrawn|purchase of|purchased for|txn of|transaction of)\s*(?:with|by|for|of|:)?\s*(?:INR|Rs\.?|₹)?\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)"#, 120),
            (#"paid\s+(?:INR|Rs\.?|₹)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)"#, 115),
            (#"purchase of\s+(?:INR|Rs\.?|₹)?\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)"#, 110),
            (#"(?m)^.*(?:debited|spent|paid to|upi|purchase).*(?:INR|Rs\.?|₹)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?).*$"#, 85),
            (#"(?:INR|Rs\.?|₹)\s*([0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?)"#, 35)
        ]

        var results: [AmountCandidate] = []
        for (pattern, baseScore) in patterns {
            for match in allMatchRanges(pattern: pattern, in: text) {
                guard let value = parseNumber(match.capture) else { continue }
                var score = baseScore
                let window = contextWindow(around: match.fullRange, in: text, radius: 48).lowercased()

                // Penalize non-spend amount contexts.
                if window.contains("due") || window.contains("outstanding") || window.contains("reminder") {
                    score -= 80
                }
                if window.contains("available") || window.contains("avl limit") || window.contains("credit limit") {
                    score -= 70
                }
                if window.contains("credited") || window.contains("received") {
                    score -= 60
                }
                if match.capture.replacingOccurrences(of: ",", with: "").count >= 10 {
                    score -= 50
                }
                if value >= 1 {
                    results.append(AmountCandidate(value: value, score: score))
                }
            }
        }
        return results.filter { $0.score > 0 }
    }

    // MARK: - Merchant

    static func extractMerchant(from text: String, subject: String) -> String? {
        let patterns: [String] = [
            #"(?:paid to|payment to|sent to|transfer to)\s+([A-Za-z0-9][A-Za-z0-9 &._'@-]{1,50})"#,
            #"towards\s+([A-Za-z0-9][A-Za-z0-9 &._'-]{1,50})"#,
            #"(?:spent on|purchase at|purchased at|txn at|transaction at|at)\s+([A-Za-z0-9][A-Za-z0-9 &._'-]{1,50})"#,
            #"to\s+VPA\s+([A-Za-z0-9._-]+@[A-Za-z0-9._-]+)"#,
            #"VPA\s+([A-Za-z0-9._-]+@[A-Za-z0-9._-]+)"#,
            #"UPI(?:/| )?ID[:\s]+([A-Za-z0-9._-]+@[A-Za-z0-9._-]+)"#,
            #"Info:\s*([A-Za-z0-9][A-Za-z0-9 &._'-]{1,50})"#,
            #"UPI-[A-Z]+-([A-Za-z0-9][A-Za-z0-9 &._'-]{1,40})"#,
            #"(?:merchant|payee|beneficiary)\s*[:=]\s*([A-Za-z0-9][A-Za-z0-9 &._'-]{1,50})"#
        ]

        for pattern in patterns {
            for raw in allMatches(pattern: pattern, in: text) {
                if let merchant = sanitizeMerchant(raw) {
                    return canonicalizeMerchant(merchant)
                }
            }
        }

        let subjectPatterns = [
            #"(?:at|on|to|for|towards)\s+([A-Za-z0-9][A-Za-z0-9 &._'-]{1,40})"#,
            #"paid to\s+([A-Za-z0-9][A-Za-z0-9 &._'-]{1,40})"#
        ]
        for pattern in subjectPatterns {
            if let raw = firstMatch(pattern: pattern, in: subject),
               let merchant = sanitizeMerchant(raw) {
                return canonicalizeMerchant(merchant)
            }
        }

        if let fromVPA = firstMatch(pattern: #"([A-Za-z0-9._-]{2,}@[A-Za-z0-9._-]{2,})"#, in: text),
           let merchant = merchantFromVPA(fromVPA) {
            return canonicalizeMerchant(merchant)
        }

        return nil
    }

    private static func sanitizeMerchant(_ raw: String) -> String? {
        var value = raw
        value = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let cutWords = [
            " on ", " for ", " with ", " ref", " utr", " not you", " avl", " available",
            " from ", " using ", " dated ", " via ", ",", "(", "."
        ]
        let lower = value.lowercased()
        for marker in cutWords {
            if let range = lower.range(of: marker) {
                let idx = value.index(value.startIndex, offsetBy: lower.distance(from: lower.startIndex, to: range.lowerBound))
                value = String(value[..<idx])
                break
            }
        }

        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "-_|:;"))

        if value.contains("@") {
            return merchantFromVPA(value)
        }

        guard value.count >= 2, value.count <= 48 else { return nil }
        if isWeakMerchant(value) { return nil }
        return prettyMerchant(value)
    }

    private static func merchantFromVPA(_ vpa: String) -> String? {
        let handle = vpa.split(separator: "@").first.map(String.init) ?? vpa
        let cleaned = handle
            .replacingOccurrences(of: #"[0-9]+$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[._-]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count >= 2, !isWeakMerchant(cleaned) else {
            return prettyMerchant(vpa)
        }
        return prettyMerchant(cleaned)
    }

    private static func canonicalizeMerchant(_ value: String) -> String {
        let key = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let alias = merchantAliases[key] { return alias }
        for (aliasKey, aliasValue) in merchantAliases where key.contains(aliasKey) {
            return aliasValue
        }
        return value
    }

    private static func prettyMerchant(_ value: String) -> String {
        let parts = value.split(separator: " ").map { part -> String in
            let s = String(part)
            guard s.count > 1 else { return s.uppercased() }
            if s == s.uppercased(), s.count <= 12 { return s }
            return s.prefix(1).uppercased() + s.dropFirst().lowercased()
        }
        return parts.joined(separator: " ")
    }

    private static func isWeakMerchant(_ value: String) -> Bool {
        let lower = value.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if noiseMerchants.contains(lower) { return true }
        if lower.range(of: #"^[0-9x*\s-]+$"#, options: .regularExpression) != nil { return true }
        if lower.count < 2 { return true }
        return false
    }

    // MARK: - Channel / category

    static func detectChannel(in text: String) -> PaymentChannel {
        let lower = text.lowercased()
        if lower.contains("upi") || lower.contains("vpa") || lower.contains("@ybl")
            || lower.contains("@okaxis") || lower.contains("@okhdfc") || lower.contains("@paytm") {
            return .upi
        }
        if lower.contains("credit card") || lower.contains("debit card") || lower.contains("card ending")
            || lower.contains("card xx") || (lower.contains("card") && lower.contains("xx")) {
            return .card
        }
        if lower.contains("netbanking") || lower.contains("net banking") || lower.contains("neft")
            || lower.contains("imps") || lower.contains("rtgs") {
            return .netBanking
        }
        if lower.contains("paytm wallet") || lower.contains("phonepe") || lower.contains("wallet") {
            return .wallet
        }
        return .unknown
    }

    static func categorize(merchant: String, text: String) -> SpendCategory {
        let blob = (merchant + " " + text).lowercased()
        let rules: [(SpendCategory, [String])] = [
            (.food, ["swiggy", "zomato", "restaurant", "cafe", "starbucks", "dominos", "mcdonald", "blinkit", "instamart", "eatclub"]),
            (.travel, ["uber", "ola", "irctc", "makemytrip", "goibibo", "indigo", "airindia", "rapido", "redbus", "fasttag", "fastag"]),
            (.shopping, ["amazon", "flipkart", "myntra", "ajio", "nykaa", "meesho", "snapdeal"]),
            (.bills, ["electricity", "broadband", "airtel", "jio", "bsnl", "water", "gas", "rent", "bescom", "act fibernet"]),
            (.entertainment, ["netflix", "spotify", "hotstar", "prime video", "bookmyshow", "sony liv", "youtube"]),
            (.health, ["pharmacy", "apollo", "1mg", "hospital", "clinic", "pharmeasy", "medplus"]),
            (.transfer, ["self transfer", "to self", "own account", "money transferred"])
        ]
        for (category, keywords) in rules {
            if keywords.contains(where: { blob.contains($0) }) {
                return category
            }
        }
        return .other
    }

    // MARK: - Helpers

    private struct RegexCapture {
        let capture: String
        let fullRange: Range<String.Index>
    }

    private static func firstMatch(pattern: String, in text: String) -> String? {
        allMatches(pattern: pattern, in: text).first
    }

    private static func allMatches(pattern: String, in text: String) -> [String] {
        allMatchRanges(pattern: pattern, in: text).map(\.capture)
    }

    private static func allMatchRanges(pattern: String, in text: String) -> [RegexCapture] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { match in
            guard match.numberOfRanges > 1,
                  let captureRange = Range(match.range(at: 1), in: text),
                  let fullRange = Range(match.range, in: text) else { return nil }
            return RegexCapture(capture: String(text[captureRange]), fullRange: fullRange)
        }
    }

    private static func contextWindow(around range: Range<String.Index>, in text: String, radius: Int) -> String {
        let start = text.index(range.lowerBound, offsetBy: -radius, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(range.upperBound, offsetBy: radius, limitedBy: text.endIndex) ?? text.endIndex
        return String(text[start..<end])
    }

    private static func parseNumber(_ raw: String) -> Double? {
        Double(raw.replacingOccurrences(of: ",", with: ""))
    }
}
