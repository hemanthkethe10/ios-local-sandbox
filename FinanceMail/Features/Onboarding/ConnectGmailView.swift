import SwiftUI
import SwiftData

struct ConnectGmailView: View {
    @EnvironmentObject private var auth: GoogleAuthService
    @EnvironmentObject private var sync: SyncService
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Gmail")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.ink)

                Text("Connect your Gmail to pull bank, UPI, and card alerts. Mail stays on device; only read-only access is requested.")
                    .font(.body)
                    .foregroundStyle(Theme.muted)

                statusCard

                if auth.isSignedIn {
                    Button {
                        Task { await sync.sync(modelContext: modelContext, reparseExisting: true) }
                    } label: {
                        Label(
                            sync.isSyncing ? "Syncing…" : "Sync & re-parse spends",
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(sync.isSyncing)

                    Text("Re-parse updates merchant names and amounts for mail already synced.")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)

                    Button("Disconnect Gmail", role: .destructive) {
                        auth.signOut()
                    }
                    .frame(maxWidth: .infinity)
                } else {
                    Button {
                        auth.signIn()
                    } label: {
                        Label("Connect Gmail", systemImage: "envelope.badge")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(!AppConfig.isGoogleConfigured)
                }

                setupHints
            }
            .padding(20)
        }
        .financeBackground()
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: auth.isSignedIn ? "checkmark.seal.fill" : "envelope")
                    .foregroundStyle(auth.isSignedIn ? Theme.accent : Theme.muted)
                Text(auth.isSignedIn ? "Connected" : "Not connected")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
            }
            if let email = auth.userEmail {
                Text(email)
                    .foregroundStyle(Theme.muted)
            }
            if let synced = sync.lastSyncedAt {
                Text("Last sync \(synced.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            if let status = sync.statusMessage {
                Text(status)
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
            }
            if let error = auth.lastError ?? sync.lastError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Theme.danger)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var setupHints: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Setup checklist")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            checklistRow(AppConfig.isGoogleConfigured, "Google iOS Client ID configured")
            checklistRow(auth.isSignedIn, "Signed in with a Gmail test user")
            Text("Bundle ID must be com.hemanthk.FinanceMail (or update both Xcode and Google Cloud).")
                .font(.caption)
                .foregroundStyle(Theme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func checklistRow(_ done: Bool, _ title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? Theme.accent : Theme.muted)
            Text(title)
                .foregroundStyle(Theme.ink)
        }
        .font(.subheadline)
    }
}
