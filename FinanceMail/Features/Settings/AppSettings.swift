import SwiftUI
import Combine

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("appearanceMode") private var appearanceModeRaw: String = AppearanceMode.system.rawValue
    @AppStorage("dailyNotificationsEnabled") var dailyNotificationsEnabled = false
    @AppStorage("dailyNotificationHour") var dailyNotificationHour = 21
    @AppStorage("dailyNotificationMinute") var dailyNotificationMinute = 0
    @AppStorage("goldNotificationsEnabled") var goldNotificationsEnabled = false
    @AppStorage("billDueNotificationsEnabled") var billDueNotificationsEnabled = false
    @AppStorage("jewelleryCityPreset") private var jewelleryCityPresetRaw: String = JewelleryCityPreset.chennai.rawValue
    @AppStorage("jewelleryMakingPercent") private var jewelleryMakingPercentStored: Double = JewelleryCityPreset.chennai.defaultMakingPercent
    @AppStorage("showJewelleryEstimate") var showJewelleryEstimate = true

    var jewelleryMakingPercent: Double {
        get { jewelleryMakingPercentStored }
        set {
            jewelleryMakingPercentStored = newValue
            objectWillChange.send()
        }
    }

    var jewelleryCityPreset: JewelleryCityPreset {
        get { JewelleryCityPreset(rawValue: jewelleryCityPresetRaw) ?? .chennai }
        set {
            jewelleryCityPresetRaw = newValue.rawValue
            if newValue != .custom {
                jewelleryMakingPercentStored = newValue.defaultMakingPercent
            }
            objectWillChange.send()
        }
    }

    var appearanceMode: AppearanceMode {
        get { AppearanceMode(rawValue: appearanceModeRaw) ?? .system }
        set {
            appearanceModeRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    var notificationTimeLabel: String {
        let comps = DateComponents(hour: dailyNotificationHour, minute: dailyNotificationMinute)
        let date = Calendar.current.date(from: comps) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    func setNotificationTime(from date: Date) {
        let comps = Calendar.current.dateComponents([.hour, .minute], from: date)
        dailyNotificationHour = comps.hour ?? 21
        dailyNotificationMinute = comps.minute ?? 0
        objectWillChange.send()
    }

    var notificationDate: Date {
        get {
            Calendar.current.date(
                from: DateComponents(hour: dailyNotificationHour, minute: dailyNotificationMinute)
            ) ?? .now
        }
        set { setNotificationTime(from: newValue) }
    }
}
