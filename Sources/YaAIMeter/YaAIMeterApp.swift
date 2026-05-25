import SwiftUI
import YaAIMeterCore

enum MenuBarContent: String, CaseIterable, Identifiable {
    case percentRemaining, percentConsumed, timeToReset, combined, combinedConsumed, iconOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .percentRemaining: return "% remaining"
        case .percentConsumed: return "% consumed"
        case .timeToReset: return "Time to reset"
        case .combined: return "% remaining + time"
        case .combinedConsumed: return "% consumed + time"
        case .iconOnly: return "Icon only"
        }
    }
}

@main
struct YaAIMeterApp: App {
    @StateObject private var store = Store(provider: ClaudeOAuthUsageProvider())
    @AppStorage("menuBarContent") private var menuBarContentRaw = MenuBarContent.percentRemaining.rawValue

    init() { NSApplication.shared.setActivationPolicy(.accessory) }

    var body: some Scene {
        MenuBarExtra {
            DropdownView(store: store)
        } label: {
            MenuBarLabelView(store: store,
                             content: MenuBarContent(rawValue: menuBarContentRaw) ?? .percentRemaining)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView(store: store) }
    }
}
