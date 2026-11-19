import SwiftUI

struct RootTabView: View {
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

            ConnectGmailView()
                .tabItem {
                    Label("Gmail", systemImage: "envelope")
                }
        }
        .tint(Theme.accent)
    }
}
