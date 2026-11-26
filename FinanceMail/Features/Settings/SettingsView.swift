import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var settings: AppSettings
    @Query(sort: \Transaction.date, order: .reverse) private var transactions: [Transaction]
    @Query(sort: \CreditCardBill.dueDate, order: .forward) private var bills: [CreditCardBill]

    @State private var notificationStatusMessage: String?
    @State private var goldNotificationStatusMessage: String?

    var body: some View {
        NavigationStack {
            List {
                appearanceSection
                jewellerySection
                notificationsSection
                goldNotificationsSection
                billNotificationsSection
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var appearanceSection: some View {
        Section {
            Picker("Appearance", selection: Binding(
                get: { settings.appearanceMode },
                set: { settings.appearanceMode = $0 }
            )) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
        } header: {
            Text("Appearance")
        } footer: {
            Text("Choose Light, Dark, or follow the system setting.")
        }
        .listRowBackground(Theme.card)
    }

    private var notificationsSection: some View {
        Section {
            Toggle("Daily spend summary", isOn: Binding(
                get: { settings.dailyNotificationsEnabled },
                set: { enabled in
                    Task { await setNotificationsEnabled(enabled) }
                }
            ))

            if settings.dailyNotificationsEnabled {
                DatePicker(
                    "Remind me at",
                    selection: Binding(
                        get: { settings.notificationDate },
                        set: { newValue in
                            settings.notificationDate = newValue
                            Task { await refreshNotifications() }
                        }
                    ),
                    displayedComponents: .hourAndMinute
                )

                let total = DailySpendNotificationService.last24HoursTotal(in: transactions)
                let count = DailySpendNotificationService.last24HoursCount(in: transactions)
                Text("Preview: \(total.inrString) · \(count) spends in last 24h")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }

            if let notificationStatusMessage {
                Text(notificationStatusMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("You'll get a local reminder with how much you spent in the previous 24 hours. Content refreshes whenever you open the app.")
        }
        .listRowBackground(Theme.card)
    }

    private var jewellerySection: some View {
        Section {
            Toggle("Show jewellery estimate", isOn: $settings.showJewelleryEstimate)

            Picker("City preset", selection: Binding(
                get: { settings.jewelleryCityPreset },
                set: { settings.jewelleryCityPreset = $0 }
            )) {
                ForEach(JewelleryCityPreset.allCases) { city in
                    Text(city.title).tag(city)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Making charges")
                    Spacer()
                    Text(settings.jewelleryMakingPercent.percentString(fractionDigits: 0))
                        .foregroundStyle(Theme.muted)
                        .monospacedDigit()
                }
                Slider(
                    value: Binding(
                        get: { settings.jewelleryMakingPercent },
                        set: { value in
                            settings.jewelleryMakingPercent = value.rounded()
                            settings.jewelleryCityPreset = .custom
                        }
                    ),
                    in: 5...25,
                    step: 1
                )
            }
        } header: {
            Text("Jewellery estimate")
        } footer: {
            Text("Estimate = GoldAPI landed bullion (duty + GST stripped for base) + making % + 3% GST. City presets are typical midpoints, not jeweller quotes.")
        }
        .listRowBackground(Theme.card)
    }

    private var goldNotificationsSection: some View {
        Section {
            Toggle("Gold rate updates", isOn: Binding(
                get: { settings.goldNotificationsEnabled },
                set: { enabled in
                    Task { await setGoldNotificationsEnabled(enabled) }
                }
            ))

            if let goldNotificationStatusMessage {
                Text(goldNotificationStatusMessage)
                    .font(.caption)
                    .foregroundStyle(Theme.danger)
            }
        } header: {
            Text("Gold")
        } footer: {
            Text("Get a local alert when today's gold rate is refreshed and the daily change updates.")
        }
        .listRowBackground(Theme.card)
    }

    private var billNotificationsSection: some View {
        Section {
            Toggle("Credit card due dates", isOn: Binding(
                get: { settings.billDueNotificationsEnabled },
                set: { enabled in
                    Task { await setBillNotificationsEnabled(enabled) }
                }
            ))
        } header: {
            Text("Bills")
        } footer: {
            Text("After Gmail sync finds credit-card bills, you'll get local reminders 3 days before, 1 day before, and on the due date.")
        }
        .listRowBackground(Theme.card)
    }

    private var aboutSection: some View {
        Section("About") {
            LabeledContent("App", value: "FinanceMail")
            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
        }
        .listRowBackground(Theme.card)
    }

    private func setNotificationsEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await DailySpendNotificationService.requestAuthorization()
            if !granted {
                settings.dailyNotificationsEnabled = false
                notificationStatusMessage = "Notifications are off in system Settings. Enable them for FinanceMail to get daily summaries."
                return
            }
            notificationStatusMessage = nil
            settings.dailyNotificationsEnabled = true
        } else {
            settings.dailyNotificationsEnabled = false
            notificationStatusMessage = nil
        }
        await refreshNotifications()
    }

    private func refreshNotifications() async {
        await DailySpendNotificationService.refresh(
            transactions: transactions,
            enabled: settings.dailyNotificationsEnabled,
            hour: settings.dailyNotificationHour,
            minute: settings.dailyNotificationMinute
        )
    }

    private func setGoldNotificationsEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await GoldPriceNotificationService.requestAuthorization()
            if !granted {
                settings.goldNotificationsEnabled = false
                goldNotificationStatusMessage = "Notifications are off in system Settings. Enable them for FinanceMail to get gold rate alerts."
                return
            }
            goldNotificationStatusMessage = nil
            settings.goldNotificationsEnabled = true
        } else {
            settings.goldNotificationsEnabled = false
            goldNotificationStatusMessage = nil
        }
    }

    private func setBillNotificationsEnabled(_ enabled: Bool) async {
        if enabled {
            let granted = await BillDueNotificationService.requestAuthorization()
            if !granted {
                settings.billDueNotificationsEnabled = false
                return
            }
            settings.billDueNotificationsEnabled = true
        } else {
            settings.billDueNotificationsEnabled = false
        }
        await BillDueNotificationService.refresh(
            bills: Array(bills),
            enabled: settings.billDueNotificationsEnabled
        )
    }
}
