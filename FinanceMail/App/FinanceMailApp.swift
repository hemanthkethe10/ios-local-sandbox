import SwiftUI
import SwiftData

@main
struct FinanceMailApp: App {
    @StateObject private var auth: GoogleAuthService
    @StateObject private var sync: SyncService
    @StateObject private var settings = AppSettings()
    @StateObject private var gold = GoldPriceService()

    init() {
        let authService = GoogleAuthService()
        _auth = StateObject(wrappedValue: authService)
        _sync = StateObject(wrappedValue: SyncService(auth: authService))
    }

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Transaction.self, SkipRule.self, MerchantAlias.self, CreditCardBill.self])
        let configuration = ModelConfiguration(
            "FinanceMailStore_v4",
            schema: schema,
            isStoredInMemoryOnly: false
        )
        do {
            let container = try ModelContainer(for: schema, configurations: [configuration])
            SampleData.seedIfNeeded(context: ModelContext(container))
            // #region agent log
            AgentDebugLog.log(
                "ModelContainer created",
                hypothesisId: "H1",
                location: "FinanceMailApp.swift:ModelContainer",
                data: ["store": "v4", "recreated": false]
            )
            // #endregion
            return container
        } catch {
            // Schema upgrades can fail on older local stores — recreate once.
            // #region agent log
            AgentDebugLog.log(
                "ModelContainer initial create failed; recreating",
                hypothesisId: "H1",
                location: "FinanceMailApp.swift:ModelContainer",
                data: ["error": String(describing: error)]
            )
            // #endregion
            let url = configuration.url
            try? FileManager.default.removeItem(at: url)
            do {
                let container = try ModelContainer(for: schema, configurations: [configuration])
                SampleData.seedIfNeeded(context: ModelContext(container))
                // #region agent log
                AgentDebugLog.log(
                    "ModelContainer recreated after wipe",
                    hypothesisId: "H1",
                    location: "FinanceMailApp.swift:ModelContainer",
                    data: ["store": "v4", "recreated": true]
                )
                // #endregion
                return container
            } catch {
                // #region agent log
                AgentDebugLog.log(
                    "ModelContainer fatal failure",
                    hypothesisId: "H1",
                    location: "FinanceMailApp.swift:ModelContainer",
                    data: ["error": String(describing: error)]
                )
                // #endregion
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(auth)
                .environmentObject(sync)
                .environmentObject(settings)
                .environmentObject(gold)
                .preferredColorScheme(settings.appearanceMode.colorScheme)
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
