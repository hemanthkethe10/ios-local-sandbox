import Foundation

enum SpendInsightBuilder {
    static func insights(for transaction: Transaction, all: [Transaction]) -> [String] {
        var lines: [String] = []

        lines.append("Amount spent: \(transaction.amount.inrString)")

        let merchantTotal = all
            .filter { SkipRuleMatcher.normalizeMerchant($0.merchant) == SkipRuleMatcher.normalizeMerchant(transaction.merchant) }
            .reduce(0.0) { $0 + $1.amount }
        if merchantTotal > transaction.amount {
            lines.append("Total with \(transaction.merchant): \(merchantTotal.inrString)")
        }

        let monthTotal = InsightsCalculator.monthTotal(all)
        if monthTotal > 0 {
            let share = Int((transaction.amount / monthTotal) * 100)
            lines.append("This is \(share)% of your last 30 days spend")
        }

        let blob = (transaction.emailSubject + " " + transaction.emailBody + " " + transaction.merchant).lowercased()

        if blob.contains("bill") || blob.contains("due") || blob.contains("payment reminder") || blob.contains("outstanding") {
            lines.append("Looks like a bill / payment reminder — confirm due date in the mail body")
        } else if transaction.channel == .card {
            lines.append("Card spend alert — useful when reconciling your credit/debit card statement")
        } else if transaction.channel == .upi {
            lines.append("UPI debit alert — verify payee and UPI reference in the mail body")
        } else if transaction.category == .bills {
            lines.append("Categorized as Bills — consider tagging this as rent/utilities if recurring")
        } else if transaction.category == .transfer {
            lines.append("Transfer-like activity — remove it if this is not a personal spend")
        }

        if transaction.needsReview {
            lines.append("Needs review — merchant/amount may need a quick check")
        }

        if !transaction.tags.isEmpty {
            lines.append("Tags: " + transaction.tags.joined(separator: ", "))
        }

        return lines
    }
}
