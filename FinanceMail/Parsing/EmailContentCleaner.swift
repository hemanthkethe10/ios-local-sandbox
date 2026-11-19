import Foundation
import SwiftSoup

/// Normalizes email HTML/plain text into clean parseable content.
enum EmailContentCleaner {
    static func clean(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let looksLikeHTML = trimmed.contains("<") && trimmed.contains(">")
        let text = looksLikeHTML ? htmlToText(trimmed) : trimmed
        return normalizeWhitespace(text)
    }

    static func htmlToText(_ html: String) -> String {
        do {
            let document = try SwiftSoup.parse(html)
            try document.select("script, style, noscript, head").remove()
            // Prefer visible body text; fall back to whole document.
            if let body = try document.body() {
                let bodyText = try body.text(trimAndNormaliseWhitespace: true)
                if !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return bodyText
                }
            }
            return try document.text(trimAndNormaliseWhitespace: true)
        } catch {
            return fallbackStripHTML(html)
        }
    }

    static func normalizeWhitespace(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: #"\r\n|\r"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"[ \t\f\v]+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fallbackStripHTML(_ html: String) -> String {
        var text = html
        for tag in ["br", "p", "div", "tr", "li", "h1", "h2", "h3", "h4"] {
            text = text.replacingOccurrences(
                of: #"</?\#(tag)[^>]*>"#,
                with: "\n",
                options: [.regularExpression, .caseInsensitive]
            )
        }
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        return text
    }
}
