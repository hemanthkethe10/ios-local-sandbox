import Foundation
import SwiftData

@MainActor
final class SyncService: ObservableObject {
    @Published var isSyncing = false
    @Published var lastSyncedAt: Date?
    @Published var statusMessage: String?
    @Published var lastError: String?

    private let gmail = GmailService()
    private let auth: GoogleAuthService

    init(auth: GoogleAuthService) {
        self.auth = auth
    }

    /// Fetches mail and upserts spends. Pass `reparseExisting: true` after parser improvements
    /// so already-saved rows get corrected amounts/merchants.
    func sync(modelContext: ModelContext, reparseExisting: Bool = true) async {
        guard auth.isSignedIn else {
            lastError = "Connect Gmail before syncing."
            return
        }
        guard !isSyncing else { return }

        isSyncing = true
        lastError = nil
        statusMessage = "Fetching mail…"
        defer { isSyncing = false }

        do {
            let token = try await auth.accessToken()
            statusMessage = "Fetching last \(AppConfig.gmailLookbackDays) days…"
            let summaries = try await gmail.listSpendMessages(accessToken: token)
            let skipRules = (try? modelContext.fetch(FetchDescriptor<SkipRule>())) ?? []
            let aliases = (try? modelContext.fetch(FetchDescriptor<MerchantAlias>())) ?? []
            statusMessage = "Parsing \(summaries.count) messages…"

            var inserted = 0
            var updated = 0
            var reviewed = 0
            var skipped = 0
            var ignoredNonSpend = 0

            for summary in summaries {
                let existing = findTransaction(gmailId: summary.id, in: modelContext)
                if existing != nil && !reparseExisting {
                    skipped += 1
                    continue
                }

                let detail = try await gmail.fetchMessage(id: summary.id, accessToken: token)

                // Exact message skip (removed earlier).
                if skipRules.contains(where: { $0.gmailMessageId == detail.id }) {
                    skipped += 1
                    continue
                }

                // Drop reminder / credit / OTP / statement mails before upsert.
                let cleanedBody = EmailContentCleaner.clean(detail.plainBody)
                let kind = MailKindClassifier.classify(
                    subject: detail.subject,
                    body: cleanedBody.isEmpty ? detail.snippet : cleanedBody,
                    from: detail.from
                )
                if !kind.shouldCreateSpend {
                    ignoredNonSpend += 1
                    // If an old bad parse exists for this mail, remove it on reparse.
                    if reparseExisting, let existing {
                        modelContext.delete(existing)
                    }
                    continue
                }

                guard let parsed = TransactionParser.parse(message: detail) else {
                    skipped += 1
                    continue
                }

                if SkipRuleMatcher.shouldSkip(
                    messageId: detail.id,
                    subject: detail.subject,
                    from: detail.from,
                    merchant: parsed.merchant,
                    rules: skipRules
                ) {
                    skipped += 1
                    continue
                }

                let bodyText = EmailContentCleaner.clean(detail.plainBody)
                let snippet = usefulSnippet(detail: detail, parsed: parsed)
                let merchant = MerchantNameService.resolve(parsed.merchant, aliases: aliases)

                if let existing {
                    let previousTags = existing.tags
                    existing.amount = parsed.amount
                    existing.currency = parsed.currency
                    existing.merchant = merchant
                    existing.category = parsed.category
                    existing.channel = parsed.channel
                    existing.date = parsed.date
                    existing.emailSubject = detail.subject
                    existing.emailSnippet = snippet
                    existing.emailFrom = detail.from
                    existing.emailBody = bodyText
                    existing.needsReview = parsed.needsReview
                    existing.tags = previousTags
                    updated += 1
                } else {
                    let tx = Transaction(
                        amount: parsed.amount,
                        currency: parsed.currency,
                        merchant: merchant,
                        category: parsed.category,
                        channel: parsed.channel,
                        date: parsed.date,
                        emailSubject: detail.subject,
                        emailSnippet: snippet,
                        emailFrom: detail.from,
                        emailBody: bodyText,
                        gmailMessageId: detail.id,
                        needsReview: parsed.needsReview
                    )
                    modelContext.insert(tx)
                    inserted += 1
                }

                if parsed.needsReview { reviewed += 1 }
            }

            if inserted > 0 || updated > 0 {
                clearSampleData(in: modelContext)
            }

            statusMessage = "Checking credit card bills…"
            let billStats = try await syncBills(accessToken: token, modelContext: modelContext)

            try modelContext.save()
            lastSyncedAt = .now
            statusMessage = "Sync done — \(inserted) new, \(updated) updated, \(ignoredNonSpend) non-spends ignored, \(skipped) skipped"
                + (reviewed > 0 ? " (\(reviewed) need review)" : "")
                + "; bills \(billStats.inserted) new / \(billStats.updated) updated."
            // #region agent log
            AgentDebugLog.log(
                "Sync finished",
                hypothesisId: "H4",
                location: "SyncService.swift:sync",
                data: [
                    "inserted": inserted,
                    "updated": updated,
                    "ignoredNonSpend": ignoredNonSpend,
                    "billsInserted": billStats.inserted,
                    "billsUpdated": billStats.updated,
                    "billsListed": billStats.listed,
                    "billsParsed": billStats.parsed
                ]
            )
            // #endregion
        } catch {
            // #region agent log
            AgentDebugLog.log(
                "Sync failed",
                hypothesisId: "H4",
                location: "SyncService.swift:sync",
                data: ["error": error.localizedDescription]
            )
            // #endregion
            lastError = error.localizedDescription
            statusMessage = nil
        }
    }

    private struct BillSyncStats {
        var inserted = 0
        var updated = 0
        var listed = 0
        var parsed = 0
    }

    private func syncBills(accessToken: String, modelContext: ModelContext) async throws -> BillSyncStats {
        let summaries = try await gmail.listBillMessages(accessToken: accessToken)
        var stats = BillSyncStats()
        stats.listed = summaries.count

        for summary in summaries {
            let detail = try await gmail.fetchMessage(id: summary.id, accessToken: accessToken)
            let cleanedBody = EmailContentCleaner.clean(detail.plainBody)
            let kind = MailKindClassifier.classify(
                subject: detail.subject,
                body: cleanedBody.isEmpty ? detail.snippet : cleanedBody,
                from: detail.from
            )
            // Only keep reminder / statement-like mails from the bill query.
            guard kind == .reminder || kind == .statement || kind == .other else { continue }
            guard let parsed = CreditCardBillParser.parse(message: detail) else { continue }
            stats.parsed += 1

            if let existing = findBill(gmailId: detail.id, in: modelContext) {
                existing.issuer = parsed.issuer
                existing.cardLast4 = parsed.cardLast4
                existing.totalDue = parsed.totalDue
                existing.minDue = parsed.minDue
                existing.dueDate = parsed.dueDate
                existing.emailSubject = detail.subject
                existing.emailFrom = detail.from
                existing.emailSnippet = detail.snippet
                existing.updatedAt = .now
                stats.updated += 1
            } else {
                let bill = CreditCardBill(
                    gmailMessageId: detail.id,
                    issuer: parsed.issuer,
                    cardLast4: parsed.cardLast4,
                    totalDue: parsed.totalDue,
                    minDue: parsed.minDue,
                    dueDate: parsed.dueDate,
                    emailSubject: detail.subject,
                    emailFrom: detail.from,
                    emailSnippet: detail.snippet
                )
                modelContext.insert(bill)
                stats.inserted += 1
            }
        }
        return stats
    }

    private func findBill(gmailId: String, in context: ModelContext) -> CreditCardBill? {
        let predicate = #Predicate<CreditCardBill> { $0.gmailMessageId == gmailId }
        var descriptor = FetchDescriptor<CreditCardBill>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func usefulSnippet(detail: GmailMessageDetail, parsed: ParsedSpend) -> String {
        let body = detail.plainBody.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        if !body.isEmpty {
            return String(body.prefix(220))
        }
        return detail.snippet.isEmpty
            ? "\(parsed.merchant) · \(parsed.amount)"
            : detail.snippet
    }

    private func findTransaction(gmailId: String, in context: ModelContext) -> Transaction? {
        let predicate = #Predicate<Transaction> { $0.gmailMessageId == gmailId }
        var descriptor = FetchDescriptor<Transaction>(predicate: predicate)
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    private func clearSampleData(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<Transaction>())) ?? []
        for sample in all where sample.gmailMessageId.hasPrefix("sample-") {
            context.delete(sample)
        }
    }
}
