import Foundation
import SwiftData

enum SampleData {
    static func seedIfNeeded(context: ModelContext) {
        var descriptor = FetchDescriptor<Transaction>()
        descriptor.fetchLimit = 1
        let existing = (try? context.fetch(descriptor)) ?? []
        guard existing.isEmpty else { return }

        let calendar = Calendar.current
        let samples: [(Double, String, SpendCategory, PaymentChannel, Int, [String])] = [
            (429, "Swiggy", .food, .upi, -1, ["food", "personal"]),
            (312, "SWIGGY BANGALORE", .food, .upi, 0, ["food"]),
            (1899, "Amazon", .shopping, .card, -2, ["shopping"]),
            (499, "Amazon Retail", .shopping, .card, -16, ["shopping"]),
            (250, "Uber", .travel, .upi, -2, ["travel", "work"]),
            (180, "Uber Trip", .travel, .upi, -7, ["travel"]),
            (799, "Netflix", .entertainment, .card, -5, ["subscription"]),
            (1450, "Apollo Pharmacy", .health, .upi, -6, ["health"]),
            (3200, "Airtel Broadband", .bills, .netBanking, -8, ["bills", "subscription"]),
            (560, "Zomato", .food, .upi, -9, ["food"]),
            (390, "Zomato Order", .food, .upi, -3, ["food"]),
            (2200, "Flipkart", .shopping, .card, -12, ["shopping"]),
            (180, "Rapido", .travel, .wallet, -13, ["travel"]),
            (999, "Spotify", .entertainment, .card, -15, ["subscription"]),
            (650, "Swiggy Instamart", .food, .upi, -11, ["food"])
        ]

        for (amount, merchant, category, channel, dayOffset, tags) in samples {
            let date = calendar.date(byAdding: .day, value: dayOffset, to: .now) ?? .now
            let hourShift = abs(dayOffset) % 10
            let stamped = calendar.date(byAdding: .hour, value: -hourShift, to: date) ?? date
            let body = "Rs.\(Int(amount)).00 debited for \(merchant) on \(stamped.formatted(date: .abbreviated, time: .omitted)). This is sample mail body for demo insights."
            let tx = Transaction(
                amount: amount,
                merchant: merchant,
                category: category,
                channel: channel,
                date: stamped,
                emailSubject: "Sample: \(merchant) Rs.\(Int(amount))",
                emailSnippet: String(body.prefix(120)),
                emailFrom: "alerts@examplebank.com",
                emailBody: body,
                gmailMessageId: "sample-\(merchant)-\(dayOffset)-\(Int(amount))",
                needsReview: false,
                tags: tags
            )
            context.insert(tx)
        }
        try? context.save()
    }
}
