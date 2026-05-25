import SwiftUI
import ServiceManagement
import YaAIMeterCore

struct SettingsView: View {
    @ObservedObject var store: Store

    var body: some View {
        TabView {
            GeneralSettingsView(store: store)
                .tabItem { Label("General", systemImage: "gearshape") }
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 380)
    }
}

private struct GeneralSettingsView: View {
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
    }

    private var tokenStatus: String {
        switch store.lastError {
        case .notLoggedIn: return "Not logged in"
        case .tokenExpired: return "Expired — run `claude login`"
        default: return "OK"
        }
    }
}

private struct AboutView: View {
    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return v ?? "0.1.0"
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "gauge.with.dots.needle.50percent")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
            Text("ya-ai-meter").font(.title2).bold()
            Text("Version \(version)").font(.caption).foregroundStyle(.secondary)
            Text("Lightweight menu-bar meter for Claude usage — 5h session, weekly limit, and pace, read from your Claude Code login.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
            Text("Usage data comes from an unofficial Anthropic endpoint and may change.")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.tertiary)
                .padding(.horizontal)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
