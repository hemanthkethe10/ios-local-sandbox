import SwiftUI

enum Theme {
    static let backgroundTop = Color(red: 0.93, green: 0.96, blue: 0.94)
    static let backgroundBottom = Color(red: 0.86, green: 0.91, blue: 0.88)
    static let ink = Color(red: 0.12, green: 0.18, blue: 0.16)
    static let muted = Color(red: 0.35, green: 0.42, blue: 0.39)
    static let accent = Color(red: 0.15, green: 0.52, blue: 0.42)
    static let card = Color.white.opacity(0.72)
    static let danger = Color(red: 0.75, green: 0.28, blue: 0.28)

    static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [backgroundTop, backgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

struct ScreenBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.backgroundGradient.ignoresSafeArea())
    }
}

extension View {
    func financeBackground() -> some View {
        modifier(ScreenBackground())
    }
}

extension Double {
    var inrString: String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = "INR"
        formatter.currencySymbol = "₹"
        formatter.minimumFractionDigits = truncatingRemainder(dividingBy: 1) == 0 ? 0 : 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: self)) ?? String(format: "₹%.2f", self)
    }
}
