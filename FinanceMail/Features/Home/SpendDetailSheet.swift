import SwiftUI
import SwiftData

struct SpendDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var transaction: Transaction
    let allTransactions: [Transaction]

    @Query private var aliases: [MerchantAlias]

    @State private var editedMerchant: String = ""
    @State private var applyToSimilar = true
    @State private var newTag = ""
    @State private var showBody = false
    @State private var confirmRemove = false
    @State private var renameMessage: String?

    private let suggestedTags = ["personal", "work", "family", "reimbursable", "subscription", "one-time", "ignore-later"]

    private var similarNames: [String] {
        MerchantNameService.similarMerchantNames(to: transaction.merchant, in: allTransactions)
    }

    private var merchantHistory: [Transaction] {
        MerchantNameService.history(for: transaction.merchant, in: allTransactions, excluding: transaction.id)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    merchantCard
                    historyCard
                    insightsCard
                    tagsCard
                    mailCard
                    removeButton
                }
                .padding(20)
            }
            .financeBackground()
            .navigationTitle("Spend details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                editedMerchant = transaction.merchant
            }
            .confirmationDialog(
                "Remove this spend?",
                isPresented: $confirmRemove,
                titleVisibility: .visible
            ) {
                Button("Remove and skip similar mails", role: .destructive) {
                    removeAndSkip()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Future alerts with the same sender + similar subject/merchant will be skipped during sync.")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(transaction.merchant)
                .font(.title2.bold())
                .foregroundStyle(Theme.ink)
            Text(transaction.amount.inrString)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.accent)
            HStack(spacing: 8) {
                chip(transaction.category.displayName)
                chip(transaction.channel.displayName)
                chip(transaction.date.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var merchantCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Merchant")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            TextField("Merchant name", text: $editedMerchant)
                .textInputAutocapitalization(.words)
                .padding(10)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            Toggle("Tag / rename similar merchant names", isOn: $applyToSimilar)
                .tint(Theme.accent)

            if applyToSimilar, similarNames.count > 1 {
                Text("Will update \(similarNames.count) names:")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                Text(similarNames.joined(separator: " · "))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.ink)
            }

            Button {
                saveMerchantRename()
            } label: {
                Label("Save merchant name", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .disabled(editedMerchant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if let renameMessage {
                Text(renameMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Payment history")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            let relatedTotal = ([transaction] + merchantHistory).reduce(0.0) { $0 + $1.amount }
            Text("Last payment plus earlier spends with this merchant · \(relatedTotal.inrString) total")
                .font(.caption)
                .foregroundStyle(Theme.muted)

            // Current payment first
            historyRow(transaction, isCurrent: true)

            if merchantHistory.isEmpty {
                Text("No earlier payments found for this merchant.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            } else {
                ForEach(merchantHistory.prefix(12)) { tx in
                    historyRow(tx, isCurrent: false)
                }
                if merchantHistory.count > 12 {
                    Text("+\(merchantHistory.count - 12) more")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func historyRow(_ tx: Transaction, isCurrent: Bool) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tx.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline.weight(isCurrent ? .semibold : .regular))
                    .foregroundStyle(Theme.ink)
                Text(tx.channel.displayName + (isCurrent ? " · this payment" : ""))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            Text(tx.amount.inrString)
                .font(.subheadline.monospacedDigit().weight(isCurrent ? .semibold : .regular))
                .foregroundStyle(isCurrent ? Theme.accent : Theme.ink)
        }
        .padding(.vertical, 4)
    }

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Insights")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            ForEach(SpendInsightBuilder.insights(for: transaction, all: allTransactions), id: \.self) { line in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 2)
                    Text(line)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var tagsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tags")
                .font(.headline)
                .foregroundStyle(Theme.ink)

            if transaction.tags.isEmpty {
                Text("No tags yet. Add one below.")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            } else {
                FlowTags(tags: transaction.tags) { tag in
                    removeTag(tag)
                }
            }

            HStack {
                TextField("Add tag", text: $newTag)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(10)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Button("Add") { addTag(newTag) }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(newTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(suggestedTags.filter { !transaction.tags.contains($0) }, id: \.self) { tag in
                        Button(tag) { addTag(tag) }
                            .buttonStyle(.bordered)
                            .tint(Theme.accent)
                            .font(.caption)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var mailCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Mail")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Spacer()
                Button(showBody ? "Hide body" : "Show mail body") {
                    withAnimation { showBody.toggle() }
                }
                .font(.caption.weight(.semibold))
            }

            labeled("Subject", transaction.emailSubject.isEmpty ? "—" : transaction.emailSubject)
            labeled("From", transaction.emailFrom.isEmpty ? "—" : transaction.emailFrom)

            if showBody {
                Text(mailBodyText)
                    .font(.footnote)
                    .foregroundStyle(Theme.ink)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .textSelection(.enabled)
            } else if !transaction.emailSnippet.isEmpty {
                Text(transaction.emailSnippet)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(3)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var removeButton: some View {
        Button(role: .destructive) {
            confirmRemove = true
        } label: {
            Label("Remove spend", systemImage: "trash")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Theme.danger)
    }

    private var mailBodyText: String {
        let body = transaction.emailBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty { return body }
        if !transaction.emailSnippet.isEmpty { return transaction.emailSnippet }
        return "Mail body was not stored for this spend. Sync again to refresh details."
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Theme.accent.opacity(0.12), in: Capsule())
            .foregroundStyle(Theme.accent)
    }

    private func saveMerchantRename() {
        let count = MerchantNameService.rename(
            transaction: transaction,
            to: editedMerchant,
            applyToSimilar: applyToSimilar,
            allTransactions: allTransactions,
            aliases: aliases,
            modelContext: modelContext
        )
        editedMerchant = transaction.merchant
        if applyToSimilar {
            renameMessage = count > 0
                ? "Updated \(count) spend\(count == 1 ? "" : "s") and linked similar names."
                : "Merchant name saved."
        } else {
            renameMessage = "Merchant name saved."
        }
    }

    private func addTag(_ raw: String) {
        let tag = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !tag.isEmpty, !transaction.tags.contains(tag) else { return }
        transaction.tags.append(tag)
        newTag = ""
        try? modelContext.save()
    }

    private func removeTag(_ tag: String) {
        transaction.tags.removeAll { $0 == tag }
        try? modelContext.save()
    }

    private func removeAndSkip() {
        let rule = SkipRuleMatcher.makeRule(from: transaction)
        modelContext.insert(rule)
        modelContext.delete(transaction)
        try? modelContext.save()
        dismiss()
    }
}

private struct FlowTags: View {
    let tags: [String]
    let onRemove: (String) -> Void

    var body: some View {
        FlexibleTagLayout(spacing: 8) {
            ForEach(tags, id: \.self) { tag in
                HStack(spacing: 4) {
                    Text(tag)
                    Button {
                        onRemove(tag)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                    }
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.accent.opacity(0.12), in: Capsule())
                .foregroundStyle(Theme.accent)
            }
        }
    }
}

/// Simple wrapping layout for tag chips.
private struct FlexibleTagLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, frame) in result.frames.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        let maxWidth = proposal.width ?? .infinity
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var width: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            width = max(width, x - spacing)
        }

        return (CGSize(width: width, height: y + rowHeight), frames)
    }
}
