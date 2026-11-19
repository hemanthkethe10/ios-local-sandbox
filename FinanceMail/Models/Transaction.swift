import Foundation
import SwiftData

enum SpendCategory: String, Codable, CaseIterable, Identifiable {
    case food
    case travel
    case shopping
    case bills
    case transfer
    case entertainment
    case health
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .food: return "Food"
        case .travel: return "Travel"
        case .shopping: return "Shopping"
        case .bills: return "Bills"
        case .transfer: return "Transfer"
        case .entertainment: return "Entertainment"
        case .health: return "Health"
        case .other: return "Other"
        }
    }
}

enum PaymentChannel: String, Codable, CaseIterable {
    case upi
    case card
    case netBanking
    case wallet
    case unknown

    var displayName: String {
        switch self {
        case .upi: return "UPI"
        case .card: return "Card"
        case .netBanking: return "Net Banking"
        case .wallet: return "Wallet"
        case .unknown: return "Unknown"
        }
    }
}

@Model
final class Transaction {
    @Attribute(.unique) var id: String
    var amount: Double
    var currency: String
    var merchant: String
    var categoryRaw: String
    var channelRaw: String
    var date: Date
    var emailSubject: String
    var emailSnippet: String
    var emailFrom: String
    var emailBody: String
    var gmailMessageId: String
    var needsReview: Bool
    var tags: [String]
    var createdAt: Date

    var category: SpendCategory {
        get { SpendCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var channel: PaymentChannel {
        get { PaymentChannel(rawValue: channelRaw) ?? .unknown }
        set { channelRaw = newValue.rawValue }
    }

    init(
        id: String = UUID().uuidString,
        amount: Double,
        currency: String = "INR",
        merchant: String,
        category: SpendCategory = .other,
        channel: PaymentChannel = .unknown,
        date: Date,
        emailSubject: String = "",
        emailSnippet: String = "",
        emailFrom: String = "",
        emailBody: String = "",
        gmailMessageId: String = "",
        needsReview: Bool = false,
        tags: [String] = [],
        createdAt: Date = .now
    ) {
        self.id = id
        self.amount = amount
        self.currency = currency
        self.merchant = merchant
        self.categoryRaw = category.rawValue
        self.channelRaw = channel.rawValue
        self.date = date
        self.emailSubject = emailSubject
        self.emailSnippet = emailSnippet
        self.emailFrom = emailFrom
        self.emailBody = emailBody
        self.gmailMessageId = gmailMessageId
        self.needsReview = needsReview
        self.tags = tags
        self.createdAt = createdAt
    }
}

/// Learned ignore rules created when the user removes a spend.
@Model
final class SkipRule {
    @Attribute(.unique) var id: String
    var gmailMessageId: String
    var merchantNormalized: String
    var senderDomain: String
    var subjectFingerprint: String
    var createdAt: Date
    var note: String

    init(
        id: String = UUID().uuidString,
        gmailMessageId: String,
        merchantNormalized: String,
        senderDomain: String,
        subjectFingerprint: String,
        createdAt: Date = .now,
        note: String = ""
    ) {
        self.id = id
        self.gmailMessageId = gmailMessageId
        self.merchantNormalized = merchantNormalized
        self.senderDomain = senderDomain
        self.subjectFingerprint = subjectFingerprint
        self.createdAt = createdAt
        self.note = note
    }
}
