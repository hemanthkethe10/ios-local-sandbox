import Foundation

enum SkipRuleMatcher {
    static func senderDomain(from rawFrom: String) -> String {
        // "HDFC Bank <alerts@hdfcbank.net>" -> hdfcbank.net
        let lower = rawFrom.lowercased()
        if let start = lower.firstIndex(of: "<"), let end = lower.firstIndex(of: ">"), start < end {
            let email = String(lower[lower.index(after: start)..<end])
            return email.split(separator: "@").last.map(String.init) ?? email
        }
        if lower.contains("@") {
            return lower.split(separator: "@").last.map(String.init) ?? lower
        }
        return lower.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func normalizeMerchant(_ merchant: String) -> String {
        merchant
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Strip amounts/dates/refs so similar alert subjects still match.
    static func subjectFingerprint(_ subject: String) -> String {
        var value = subject.lowercased()
        value = value.replacingOccurrences(
            of: #"(?:inr|rs\.?|₹)\s*[0-9]+(?:,[0-9]+)*(?:\.[0-9]{1,2})?"#,
            with: "<amt>",
            options: .regularExpression
        )
        value = value.replacingOccurrences(
            of: #"\b\d{1,2}[-/]\d{1,2}[-/]\d{2,4}\b"#,
            with: "<date>",
            options: .regularExpression
        )
        value = value.replacingOccurrences(
            of: #"\b(?:xx+|\*{2,})?\d{2,}\b"#,
            with: "<num>",
            options: .regularExpression
        )
        value = value.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func makeRule(from transaction: Transaction) -> SkipRule {
        SkipRule(
            gmailMessageId: transaction.gmailMessageId,
            merchantNormalized: normalizeMerchant(transaction.merchant),
            senderDomain: senderDomain(from: transaction.emailFrom),
            subjectFingerprint: subjectFingerprint(transaction.emailSubject),
            note: "Removed \(transaction.merchant) · \(transaction.amount)"
        )
    }

    static func shouldSkip(
        messageId: String,
        subject: String,
        from: String,
        merchant: String,
        rules: [SkipRule]
    ) -> Bool {
        guard !rules.isEmpty else { return false }
        let domain = senderDomain(from: from)
        let fingerprint = subjectFingerprint(subject)
        let merchantKey = normalizeMerchant(merchant)

        for rule in rules {
            if !rule.gmailMessageId.isEmpty, rule.gmailMessageId == messageId {
                return true
            }
            // Same sender family + same subject pattern (amounts/dates normalized).
            if !rule.senderDomain.isEmpty,
               !rule.subjectFingerprint.isEmpty,
               rule.senderDomain == domain,
               rule.subjectFingerprint == fingerprint {
                return true
            }
            // Same merchant from same bank/alerts domain.
            if !rule.merchantNormalized.isEmpty,
               rule.merchantNormalized == merchantKey,
               !rule.senderDomain.isEmpty,
               rule.senderDomain == domain {
                return true
            }
        }
        return false
    }
}
