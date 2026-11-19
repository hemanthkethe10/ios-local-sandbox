import SwiftUI
import SwiftData

@main
struct FinanceMailApp: App {
    @StateObject private var auth: GoogleAuthService
    @StateObject private var sync: SyncService

    init() {
        let authService = GoogleAuthService()
        _auth = StateObject(wrappedValue: authService)
        _sync = StateObject(wrappedValue: SyncService(auth: authService))
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Transaction.self, SkipRule.self])
        let configuration = ModelConfiguration(
            "FinanceMailStore_v2",
            schema: schema,
            isStoredInMemoryOnly: false
        )
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            SampleData.seedIfNeeded(context: ModelContext(container))
            return container
        } catch {
            // Schema upgrades can fail on older local stores — recreate once.
            let url = configuration.url
            try? FileManager.default.removeItem(at: url)
            do {
                let container = try ModelContainer(for: schema, configurations: [configuration])
                SampleData.seedIfNeeded(context: ModelContext(container))
                return container
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(auth)
                .environmentObject(sync)
                .onOpenURL { url in
                    _ = auth.handle(url: url)
                }
                .onAppear {
                    auth.configure()
                    auth.restoreSession()
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
