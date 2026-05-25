import SwiftUI
import AppKit
import ServiceManagement
import YaAIMeterCore

struct SettingsView: View {
    @ObservedObject var store: Store

    var body: some View {
        TabView {
            GeneralSettingsView(store: store)
                .tabItem { Label("General", systemImage: "gearshape") }
            PacingSettingsView()
                .tabItem { Label("Pacing", systemImage: "speedometer") }
            AboutView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 460)   // fixed width; height follows each tab's content
        .onAppear(perform: bringToFront)
    }

    // Accessory apps open the Settings window behind other apps; pull it forward.
    private func bringToFront() {
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async {
            let settings = NSApp.windows.first {
                $0.identifier?.rawValue == "com_apple_SwiftUI_Settings_window"
            }
            (settings ?? NSApp.keyWindow)?.makeKeyAndOrderFront(nil)
            settings?.orderFrontRegardless()
        }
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

private struct PacingSettingsView: View {
    @AppStorage("paceThreshold") private var paceThreshold = 5.0

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What is pacing?")
                .font(.headline)
            Text("Pacing compares how much of a limit you've used against how much of its window has passed — for both the 5-hour session and the weekly limit. If half the window is gone, \"on pace\" means you've used about half your limit.")
                .font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                legend(color: .green, title: "Headroom",
                       desc: "Using less than expected — you have room to spare.")
                legend(color: .secondary, title: "On track",
                       desc: "Using about as expected for this point in the week.")
                legend(color: .red, title: "Ahead",
                       desc: "Using faster than expected — you may run out early.")
            }

            Divider()

            Text("On-track band: ±\(Int(paceThreshold)) pp")
                .font(.headline)
            Slider(value: $paceThreshold, in: 1...20, step: 1)
            Text("How far from the expected pace still counts as \"on track\", in percentage points. A wider band means you'll only see \"headroom\" or \"ahead\" for bigger deviations. Default is ±5.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
    }

    private func legend(color: Color, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10).padding(.top, 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout).bold()
                Text(desc).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
            Text("Yet Another AI Meter").font(.subheadline).foregroundStyle(.secondary)
            Text("Version \(version)").font(.caption).foregroundStyle(.secondary)
            Text("Lightweight menu-bar meter for Claude usage — 5h session, weekly limit, and pace, read from your Claude Code login.")
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal)
            Text("Usage data comes from an unofficial Anthropic endpoint and may change.")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal)
            Text("Made with ☕ and 🍊 in Winter Garden, FL")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
            Link(destination: URL(string: "https://github.com/oscarnogueira/ya-ai-meter")!) {
                Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .font(.caption)
            .padding(.top, 2)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}
