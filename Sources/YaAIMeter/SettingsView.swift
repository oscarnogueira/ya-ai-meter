import SwiftUI
import ServiceManagement
import YaAIMeterCore

struct SettingsView: View {
    @ObservedObject var store: Store
    @AppStorage("menuBarContent") private var menuBarContentRaw = MenuBarContent.percentRemaining.rawValue
    @AppStorage("refreshSeconds") private var refreshSeconds = 90.0
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)

    var body: some View {
        Form {
            Picker("Menu bar shows", selection: $menuBarContentRaw) {
                ForEach(MenuBarContent.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Slider(value: $refreshSeconds, in: 30...600, step: 30) {
                Text("Refresh interval: \(Int(refreshSeconds))s")
            }
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { on in
                    try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                }
            LabeledContent("Token") { Text(tokenStatus) }
        }
        .padding(20)
        .frame(width: 360)
    }

    private var tokenStatus: String {
        switch store.lastError {
        case .notLoggedIn: return "Not logged in"
        case .tokenExpired: return "Expired — run `claude login`"
        default: return "OK"
        }
    }
}
