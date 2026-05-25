import SwiftUI
import AppKit
import YaAIMeterCore

struct DropdownView: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if snapshot == nil, store.lastError == nil {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                content
            }
            if let err = store.lastError { errorBanner(err) }
            Divider()
            HStack(spacing: 14) {
                if #available(macOS 14, *) {
                    SettingsLink { Image(systemName: "gearshape") }
                        .help("Settings")
                } else {
                    Button { openSettingsWindow() } label: { Image(systemName: "gearshape") }
                        .help("Settings")
                }
                Button { Task { await store.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Refresh")
                Spacer()
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .help("Quit")
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 280)
        .task { await store.refresh() }   // immediate refresh when the dropdown opens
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
                        weeklySection(w, pace: snap.pace, now: ctx.date)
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

    // Weekly section with a pace marker: the bar fill is actual usage, the tick is
    // where an even (linear) pace would put you right now.
    @ViewBuilder private func weeklySection(_ w: UsageSnapshot.Window, pace: Pace?, now: Date) -> some View {
        let expected = expectedWeeklyUtilization(resetsAt: w.resetsAt, now: now)
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text("Weekly (7d)").bold(); Spacer(); Text("\(Int(w.utilization))%") }
            PaceBar(utilization: w.utilization, expected: expected, color: paceColor(pace))
                .frame(height: 12)
            HStack(spacing: 5) {
                Image(systemName: paceIcon(pace)).font(.caption2)
                Text(paceText(pace)).font(.caption).bold()
                Spacer()
                Text("Resets in \(countdownString(seconds: w.resetsAt.timeIntervalSince(now)))")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .foregroundStyle(paceColor(pace))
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

    private func paceText(_ p: Pace?) -> String {
        switch p {
        case .ahead(let d):    return String(format: "Ahead by %.0f pp", d)
        case .onTrack:         return "On track"
        case .headroom(let d): return String(format: "Headroom %.0f pp", d)
        case nil:              return "Too early to tell"
        }
    }

    private func paceIcon(_ p: Pace?) -> String {
        switch p {
        case .ahead:    return "arrow.up.right.circle.fill"
        case .onTrack:  return "checkmark.circle.fill"
        case .headroom: return "arrow.down.right.circle.fill"
        case nil:       return "clock"
        }
    }

    private func paceColor(_ p: Pace?) -> Color {
        switch p {
        case .ahead:    return .red
        case .onTrack:  return .green
        case .headroom: return .blue
        case nil:       return .secondary
        }
    }

    // Fallback for macOS 13 (SettingsLink is 14+). Activate first so the window
    // can become key, then send the standard settings action.
    private func openSettingsWindow() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.sendAction(Selector(("showPreferencesWindow:")), to: nil, from: nil)
    }
}

/// Progress bar whose fill is actual usage and whose vertical tick marks the
/// expected (even-pace) position.
private struct PaceBar: View {
    let utilization: Double
    let expected: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let fillW = width * clamp(utilization) / 100
            let markerX = width * clamp(expected) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.18))
                Capsule().fill(color.opacity(0.85)).frame(width: fillW)
                Rectangle()                       // expected-pace marker
                    .fill(Color.primary)
                    .frame(width: 2)
                    .offset(x: markerX - 1)
                    .shadow(radius: 0.5)
            }
        }
    }

    private func clamp(_ v: Double) -> Double { min(max(v, 0), 100) }
}
