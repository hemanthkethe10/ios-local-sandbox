import Foundation

enum AppConfig {
    /// Look back this many days when scanning Gmail (1 year).
    static let gmailLookbackDays = 365

    /// Soft cap so first sync stays usable on device.
    static let gmailMaxMessages = 400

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

    private static func plistValue(for key: String) -> String? {
        guard let url = Bundle.main.url(forResource: "GoogleServiceConfig", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: String] else {
            return nil
        }
        return dict[key]
    }
}
