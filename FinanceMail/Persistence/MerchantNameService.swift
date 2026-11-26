import Foundation
import SwiftData

enum MerchantNameService {
    /// Resolve a parsed merchant through user aliases.
    static func resolve(_ merchant: String, aliases: [MerchantAlias]) -> String {
        let key = SkipRuleMatcher.normalizeMerchant(merchant)
        guard !key.isEmpty else { return merchant }
        if let exact = aliases.first(where: { $0.sourceNormalized == key }) {
            return exact.displayName
        }
        // Partial match: alias key contained in merchant or vice versa.
        for alias in aliases {
            let source = alias.sourceNormalized
            guard source.count >= 3 else { continue }
            if key.contains(source) || source.contains(key) {
                return alias.displayName
            }
        }
        return merchant
    }

    static func isSimilar(_ a: String, _ b: String) -> Bool {
        let left = SkipRuleMatcher.normalizeMerchant(a)
        let right = SkipRuleMatcher.normalizeMerchant(b)
        guard !left.isEmpty, !right.isEmpty else { return false }
        if left == right { return true }
        if left.count >= 3, right.count >= 3 {
            if left.contains(right) || right.contains(left) { return true }
        }
        let leftTokens = significantTokens(left)
        let rightTokens = significantTokens(right)
        guard !leftTokens.isEmpty, !rightTokens.isEmpty else { return false }
        return !leftTokens.isDisjoint(with: rightTokens)
    }

    /// Distinct merchant display names similar to `name`, including itself.
    static func similarMerchantNames(to name: String, in transactions: [Transaction]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for tx in transactions where isSimilar(tx.merchant, name) {
            let key = SkipRuleMatcher.normalizeMerchant(tx.merchant)
            if seen.insert(key).inserted {
                result.append(tx.merchant)
            }
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    static func history(
        for merchant: String,
        in transactions: [Transaction],
        excluding id: String? = nil
    ) -> [Transaction] {
        transactions
            .filter { isSimilar($0.merchant, merchant) && $0.id != id }
            .sorted { $0.date > $1.date }
    }

    /// Rename one spend and optionally merge similar merchant names under `newName`.
    @discardableResult
    static func rename(
        transaction: Transaction,
        to newName: String,
        applyToSimilar: Bool,
        allTransactions: [Transaction],
        aliases: [MerchantAlias],
        modelContext: ModelContext
    ) -> Int {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }

        let targets: [Transaction]
        if applyToSimilar {
            targets = allTransactions.filter { isSimilar($0.merchant, transaction.merchant) }
        } else {
            targets = [transaction]
        }

        var updated = 0
        var sourceKeys = Set<String>()
        for tx in targets {
            sourceKeys.insert(SkipRuleMatcher.normalizeMerchant(tx.merchant))
            if tx.merchant != trimmed {
                tx.merchant = trimmed
                updated += 1
            }
        }

        for key in sourceKeys where !key.isEmpty {
            upsertAlias(sourceNormalized: key, displayName: trimmed, existing: aliases, modelContext: modelContext)
        }

        try? modelContext.save()
        return updated
    }

    private static func upsertAlias(
        sourceNormalized: String,
        displayName: String,
        existing: [MerchantAlias],
        modelContext: ModelContext
    ) {
        if let alias = existing.first(where: { $0.sourceNormalized == sourceNormalized }) {
            alias.displayName = displayName
        } else {
            modelContext.insert(
                MerchantAlias(sourceNormalized: sourceNormalized, displayName: displayName)
            )
        }
    }

    private static func significantTokens(_ normalized: String) -> Set<String> {
        let stop: Set<String> = [
            "the", "and", "for", "pvt", "ltd", "limited", "india", "store",
            "online", "app", "payment", "pay", "upi"
        ]
        return Set(
            normalized
                .split(separator: " ")
                .map(String.init)
                .filter { $0.count >= 3 && !stop.contains($0) }
        )
    }
}
