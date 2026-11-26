import SwiftUI
import SwiftData

struct RootTabView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var gold: GoldPriceService

    var body: some View {
        TabView {
            SpendListView()
                .tabItem {
                    Label("Spends", systemImage: "list.bullet.rectangle")
                }

            InsightsView()
                .tabItem {
                    Label("Insights", systemImage: "chart.xyaxis.line")
                }

            GoldPriceView()
                .tabItem {
                    Label("Gold", systemImage: "circle.hexagongrid.fill")
                }

            ConnectGmailView()
                .tabItem {
                    Label("Gmail", systemImage: "envelope")
                }
        }
        .tint(Theme.accent)
        .onAppear {
            refreshDailyNotification()
            refreshGold()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshDailyNotification()
                refreshGold()
            }
        }
        .onChange(of: settings.dailyNotificationsEnabled) { _, _ in
            refreshDailyNotification()
        }
        .onChange(of: settings.dailyNotificationHour) { _, _ in
            refreshDailyNotification()
        }
        .onChange(of: settings.dailyNotificationMinute) { _, _ in
            refreshDailyNotification()
        }
        .onChange(of: settings.goldNotificationsEnabled) { _, enabled in
            if enabled, let snapshot = gold.snapshot {
                Task {
                    await GoldPriceNotificationService.notifyIfRateChanged(
                        snapshot: snapshot,
                        enabled: true
                    )
                }
            }
        }
        .onChange(of: settings.billDueNotificationsEnabled) { _, _ in
            refreshBillNotifications()
        }
    }

    private func refreshDailyNotification() {
        let txs = (try? modelContext.fetch(FetchDescriptor<Transaction>())) ?? []
        Task {
            await DailySpendNotificationService.refresh(
                transactions: txs,
                enabled: settings.dailyNotificationsEnabled,
                hour: settings.dailyNotificationHour,
                minute: settings.dailyNotificationMinute
            )
        }
        refreshBillNotifications()
    }

    private func refreshBillNotifications() {
        let bills = (try? modelContext.fetch(FetchDescriptor<CreditCardBill>())) ?? []
        Task {
            await BillDueNotificationService.refresh(
                bills: bills,
                enabled: settings.billDueNotificationsEnabled
            )
        }
    }

    private func refreshGold() {
        Task {
            await gold.refresh(force: false)
            // #region agent log
            AgentDebugLog.log(
                "RootTab gold refresh",
                hypothesisId: "H2",
                location: "RootTabView.swift:refreshGold",
                data: [
                    "hasSnapshot": gold.snapshot != nil,
                    "goldError": gold.lastError ?? "",
                    "showJewellery": settings.showJewelleryEstimate,
                    "makingPercent": settings.jewelleryMakingPercent,
                    "spot24k": gold.snapshot?.spot.inrPerGram24K ?? -1
                ]
            )
            // #endregion
            if let snapshot = gold.snapshot {
                await GoldPriceNotificationService.notifyIfRateChanged(
                    snapshot: snapshot,
                    enabled: settings.goldNotificationsEnabled
                )
            }
        }
    }
}
