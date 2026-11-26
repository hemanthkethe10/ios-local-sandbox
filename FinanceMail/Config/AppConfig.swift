import Foundation

enum AppConfig {
    /// Look back this many days when scanning Gmail (1 year).
    static let gmailLookbackDays = 365

    /// Soft cap so first sync stays usable on device.
    static let gmailMaxMessages = 400

    /// Cap for credit-card bill / due reminder mails.
    static let gmailMaxBillMessages = 80

    static var googleClientID: String {
        if let value = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String,
           !value.isEmpty,
           !value.contains("YOUR_IOS_CLIENT_ID") {
            return value
        }
        return plistValue(for: "CLIENT_ID") ?? ""
    }

    static var reversedClientID: String {
        plistValue(for: "REVERSED_CLIENT_ID") ?? ""
    }

    static var isGoogleConfigured: Bool {
        let id = googleClientID
        return !id.isEmpty && !id.contains("YOUR_IOS_CLIENT_ID")
    }

    static let gmailReadonlyScope = "https://www.googleapis.com/auth/gmail.readonly"

    /// GoldAPI.io token from Info.plist / Config.xcconfig.
    static var goldAPIAccessToken: String {
        if let value = Bundle.main.object(forInfoDictionaryKey: "GoldAPIAccessToken") as? String,
           !value.isEmpty,
           !value.contains("YOUR_GOLDAPI") {
            return value
        }
        return ""
    }

    static var isGoldAPIConfigured: Bool {
        !goldAPIAccessToken.isEmpty
    }

    /// India gold import duty (BCD + AIDC). Update after each Union Budget / customs notification.
    /// As of 13 May 2026: 10% BCD + 5% AIDC = 15%.
    static let indiaGoldImportDutyRate = 0.15

    /// GST / IGST on gold bullion (3%).
    static let indiaGoldGSTRate = 0.03

    /// Gmail search: last 1 year of debit/UPI/card spends; exclude credits/reminders/OTP/statements.
    static var gmailSpendQuery: String {
        """
        newer_than:\(gmailLookbackDays)d
        (
          subject:debited OR subject:spent OR subject:"paid to" OR subject:UPI
          OR subject:"Rs." OR subject:INR OR subject:"transaction alert" OR subject:purchase
          OR from:alerts OR from:noreply OR from:upi OR from:phonepe OR from:googlepay
        )
        -subject:credited -subject:otp -subject:refund -subject:"account statement"
        -subject:reminder -subject:"payment due" -subject:"amount due" -subject:"bill due"
        -subject:outstanding -subject:overdue -subject:"min due" -subject:"minimum due"
        -subject:"credit card bill" -subject:"statement ready" -subject:estatement
        """.replacingOccurrences(of: "\n", with: " ")
    }

    /// Gmail search for credit-card bills / due reminders (kept separate from spends).
    static var gmailBillQuery: String {
        """
        newer_than:\(gmailLookbackDays)d
        (
          subject:"credit card bill" OR subject:"payment due" OR subject:"amount due"
          OR subject:"bill due" OR subject:"minimum due" OR subject:"min due"
          OR subject:outstanding OR subject:"payment reminder" OR subject:"total amount due"
          OR subject:"statement ready" OR subject:"card bill" OR subject:overdue
        )
        -subject:otp -subject:"one time password" -subject:debited -subject:"spent on"
        """.replacingOccurrences(of: "\n", with: " ")
    }

    private static func plistValue(for key: String) -> String? {
        guard let url = Bundle.main.url(forResource: "GoogleServiceConfig", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: String] else {
            return nil
        }
        return dict[key]
    }
}
