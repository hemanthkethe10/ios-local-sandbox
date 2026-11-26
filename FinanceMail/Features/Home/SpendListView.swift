import SwiftUI
import SwiftData

struct SpendListView: View {
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var auth: GoogleAuthService
    @EnvironmentObject private var sync: SyncService
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]

    @State private var selectedTransaction: Transaction?
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if transactions.isEmpty {
                    emptyState
                } else {
                    List {
                        summaryHeader
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)

                        ForEach(transactions) { tx in
                            Button {
                                selectedTransaction = tx
                            } label: {
                                SpendRow(transaction: tx)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete(perform: deleteWithSkipRules)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .refreshable {
                        await sync.sync(modelContext: modelContext)
                    }
                }
            }
            .financeBackground()
            .navigationTitle("Spends")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if auth.isSignedIn {
                        Button {
                            Task { await sync.sync(modelContext: modelContext) }
                        } label: {
                            if sync.isSyncing {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .disabled(sync.isSyncing)
                    }
                }
            }
            .sheet(item: $selectedTransaction) { tx in
                SpendDetailSheet(transaction: tx, allTransactions: transactions)
            }
            .sheet(isPresented: $showSettings) {
                SettingsView()
                    .environmentObject(settings)
            }
        }
    }

    private var summaryHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This month")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Text(InsightsCalculator.monthTotal(transactions).inrString)
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text("Last 24h · \(InsightsCalculator.last24HoursTotal(transactions).inrString)")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.accent)
            if let status = sync.statusMessage {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            "No spends yet",
            systemImage: "chart.bar.doc.horizontal",
            description: Text(auth.isSignedIn
                ? "Pull to refresh or tap sync to scan Gmail."
                : "Sample data loads on first launch. Connect Gmail in the Gmail tab for live spends.")
        )
    }

    private func deleteWithSkipRules(at offsets: IndexSet) {
        for index in offsets {
            let tx = transactions[index]
            modelContext.insert(SkipRuleMatcher.makeRule(from: tx))
            modelContext.delete(tx)
        }
        try? modelContext.save()
    }
}

private struct SpendRow: View {
    let transaction: Transaction

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 36, height: 36)
                .background(Theme.accent.opacity(0.12), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(transaction.merchant)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Text(transaction.amount.inrString)
                        .font(.headline.monospacedDigit())
                        .foregroundStyle(Theme.ink)
                }
                HStack(spacing: 8) {
                    Text(transaction.category.displayName)
                    Text("·")
                    Text(transaction.channel.displayName)
                    Text("·")
                    Text(transaction.date, style: .date)
                    if transaction.needsReview {
                        Text("Review")
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.danger.opacity(0.12), in: Capsule())
                            .foregroundStyle(Theme.danger)
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.muted)

                if !transaction.tags.isEmpty {
                    Text(transaction.tags.prefix(3).joined(separator: " · "))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                }

                if !transaction.emailSubject.isEmpty {
                    Text(transaction.emailSubject)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted.opacity(0.9))
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .listRowBackground(Theme.card)
    }

    private var iconName: String {
        switch transaction.category {
        case .food: return "fork.knife"
        case .travel: return "car.fill"
        case .shopping: return "bag.fill"
        case .bills: return "bolt.fill"
        case .transfer: return "arrow.left.arrow.right"
        case .entertainment: return "play.rectangle.fill"
        case .health: return "cross.case.fill"
        case .other: return "creditcard.fill"
        }
    }
}
