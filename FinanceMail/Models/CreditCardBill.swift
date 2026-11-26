import Foundation
import SwiftData

@Model
final class CreditCardBill {
    @Attribute(.unique) var id: String
    var gmailMessageId: String
    var issuer: String
    var cardLast4: String
    var totalDue: Double
    var minDue: Double
    var dueDate: Date?
    var emailSubject: String
    var emailFrom: String
    var emailSnippet: String
    var isPaid: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        gmailMessageId: String,
        issuer: String,
        cardLast4: String = "",
        totalDue: Double,
        minDue: Double = 0,
        dueDate: Date? = nil,
        emailSubject: String = "",
        emailFrom: String = "",
        emailSnippet: String = "",
        isPaid: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.gmailMessageId = gmailMessageId
        self.issuer = issuer
        self.cardLast4 = cardLast4
        self.totalDue = totalDue
        self.minDue = minDue
        self.dueDate = dueDate
        self.emailSubject = emailSubject
        self.emailFrom = emailFrom
        self.emailSnippet = emailSnippet
        self.isPaid = isPaid
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
