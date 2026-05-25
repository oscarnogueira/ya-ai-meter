import SwiftUI
import AppKit
import YaAIMeterCore

struct DropdownView: View {
    @ObservedObject var store: Store
    @AppStorage("refreshSeconds") private var refreshSeconds = 90.0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if snapshot == nil, store.lastError == nil {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                content
            }
            if let err = store.lastError { errorBanner(err) }
            Divider()
            HStack {
                Button("Settings") { openSettingsWindow() }
                Button("Refresh") { Task { await store.refresh() } }
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 280)
        .task(id: refreshSeconds) {
            await store.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(refreshSeconds))
                await store.refresh()
            }
        }
    }

    private var snapshot: UsageSnapshot? {
        if case .loaded(let s) = store.state { return s }
        return nil
    }

    // TimelineView re-renders every 30s while the popover is open (and stops when it
    // closes), so the "Resets in …" countdowns advance without re-fetching.
    @ViewBuilder private var content: some View {
        if let snap = snapshot {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                VStack(alignment: .leading, spacing: 12) {
                    if let w = snap.fiveHour { section("Session 5h", utilization: w.utilization, reset: w.resetsAt, now: ctx.date) }
                    if let w = snap.sevenDay {
                        section("Weekly (7d)", utilization: w.utilization, reset: w.resetsAt, now: ctx.date)
                        if let pace = snap.pace { Text("Pace: \(paceText(pace))").font(.caption) }
                    }
                    if let extra = snap.extraUsage { extraSection(extra) }
                    Text("Updated \(snap.fetchedAt, style: .relative) ago").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func section(_ title: String, utilization: Double, reset: Date, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(title).bold(); Spacer(); Text("\(Int(utilization))%") }
            ProgressView(value: min(utilization, 100), total: 100)
            Text("Resets in \(countdownString(seconds: reset.timeIntervalSince(now)))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func extraSection(_ e: ExtraUsage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Extra usage").bold(); Spacer()
                Text(String(format: "$%.2f", e.usedDollars))
            }
            if let limit = e.limitDollars {
                Text(String(format: "of $%.2f", limit)).font(.caption).foregroundStyle(.secondary)
                ProgressView(value: min(e.utilization, 100), total: 100)
            }
        }
    }

    private func errorBanner(_ err: UsageError) -> some View {
        let msg: String
        switch err {
        case .notLoggedIn: msg = "Log in to Claude Code"
        case .tokenExpired: msg = "Token expired — run `claude login`"
        case .network: msg = "Network error (showing last data)"
        case .badResponse: msg = "Unexpected response (showing last data)"
        }
        return Text(msg).font(.caption).foregroundStyle(.orange)
    }

    private func paceText(_ p: Pace) -> String {
        switch p {
        case .ahead(let d): return String(format: "AHEAD by %.0f%%", d)
        case .onTrack: return "ON TRACK"
        case .headroom(let d): return String(format: "HEADROOM %.0f%%", d)
        }
    }

    // SettingsLink is macOS 14+; use the AppKit action for macOS 13+ compatibility.
    private func openSettingsWindow() {
        let selector = if #available(macOS 14, *) {
            Selector(("showSettingsWindow:"))
        } else {
            Selector(("showPreferencesWindow:"))
        }
        NSApp.sendAction(selector, to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
