import SwiftUI
import UIKit

enum Theme {
    static let backgroundTop = Color(
        light: Color(red: 0.93, green: 0.96, blue: 0.94),
        dark: Color(red: 0.08, green: 0.11, blue: 0.10)
    )
    static let backgroundBottom = Color(
        light: Color(red: 0.86, green: 0.91, blue: 0.88),
        dark: Color(red: 0.05, green: 0.07, blue: 0.07)
    )
    static let ink = Color(
        light: Color(red: 0.12, green: 0.18, blue: 0.16),
        dark: Color(red: 0.92, green: 0.95, blue: 0.93)
    )
    static let muted = Color(
        light: Color(red: 0.35, green: 0.42, blue: 0.39),
        dark: Color(red: 0.62, green: 0.68, blue: 0.65)
    )
    static let accent = Color(
        light: Color(red: 0.15, green: 0.52, blue: 0.42),
        dark: Color(red: 0.35, green: 0.78, blue: 0.64)
    )
    static let card = Color(
        light: Color.white.opacity(0.72),
        dark: Color.white.opacity(0.08)
    )
    static let field = Color(
        light: Color.white.opacity(0.7),
        dark: Color.white.opacity(0.1)
    )
    static let danger = Color(
        light: Color(red: 0.75, green: 0.28, blue: 0.28),
        dark: Color(red: 0.95, green: 0.45, blue: 0.45)
    )

    static let chartPalette: [Color] = [
        accent,
        Color(red: 0.20, green: 0.45, blue: 0.70),
        Color(red: 0.85, green: 0.55, blue: 0.20),
        Color(red: 0.60, green: 0.35, blue: 0.70),
        Color(red: 0.30, green: 0.60, blue: 0.55),
        Color(red: 0.75, green: 0.35, blue: 0.40),
        Color(red: 0.45, green: 0.55, blue: 0.30),
        Color(red: 0.40, green: 0.40, blue: 0.55)
    ]

    static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [backgroundTop, backgroundBottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func chartColor(at index: Int) -> Color {
        chartPalette[index % chartPalette.count]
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

extension Color {
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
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

    /// Share of `total` as a percentage string with two decimal places (e.g. "12.45%").
    func percentOf(_ total: Double, fractionDigits: Int = 2) -> String {
        guard total > 0 else { return "0.00%" }
        let value = (self / total) * 100
        return value.percentString(fractionDigits: fractionDigits)
    }

    func percentString(fractionDigits: Int = 2) -> String {
        String(format: "%.\(fractionDigits)f%%", self)
    }
}
