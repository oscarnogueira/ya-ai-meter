import SwiftUI
import YaAIMeterCore

struct MenuBarLabelView: View {
    @ObservedObject var store: Store
    let content: MenuBarContent

    // MenuBarExtra labels must be a plain Text/Image — wrapping in containers like
    // TimelineView can render an empty (invisible) status item. Keep it simple; the
    // label updates whenever the store republishes (on each refresh).
    var body: some View {
        Group {
            if content == .iconOnly, fiveHour != nil {
                Text("◔")
            } else if let text = labelText(at: Date()) {
                Text(text)
            } else {
                Text("AI·–")
            }
        }
        .help(tooltip)                        // hover summary over the menu-bar item
        .task { store.startAutoRefresh() }   // drives refresh for the app lifetime
    }

    private var snapshot: UsageSnapshot? {
        if case .loaded(let snap) = store.state { return snap }
        return nil
    }

    private var fiveHour: UsageSnapshot.Window? { snapshot?.fiveHour }

    private var tooltip: String {
        guard let snap = snapshot else {
            switch store.lastError {
            case .notLoggedIn: return "Log in to Claude Code"
            case .tokenExpired: return "Token expired — run claude login"
            default: return "ya-ai-meter — loading…"
            }
        }
        var lines: [String] = []
        if let w = snap.fiveHour {
            lines.append("Session 5h: \(sessionRemaining(utilization: w.utilization))% left · resets in \(countdownString(seconds: w.resetsAt.timeIntervalSinceNow))")
        }
        if let w = snap.sevenDay {
            var weekly = "Weekly: \(sessionRemaining(utilization: w.utilization))% left"
            if let p = snap.pace { weekly += " · \(paceLabel(p))" }
            lines.append(weekly)
        }
        if let e = snap.extraUsage {
            lines.append(String(format: "Extra usage: $%.2f", e.usedDollars))
        }
        return lines.isEmpty ? "ya-ai-meter" : lines.joined(separator: "\n")
    }

    private func paceLabel(_ p: Pace) -> String {
        switch p {
        case .ahead(let d):    return String(format: "ahead by %.0f pp", d)
        case .onTrack:         return "on track"
        case .headroom(let d): return String(format: "headroom %.0f pp", d)
        }
    }

    private func labelText(at date: Date) -> String? {
        guard content != .iconOnly, let w = fiveHour else { return nil }
        let remaining = sessionRemaining(utilization: w.utilization)
        let consumed = Int(w.utilization.rounded())
        let time = countdownString(seconds: w.resetsAt.timeIntervalSince(date))
        switch content {
        case .percentRemaining:  return "\(remaining)%"
        case .percentConsumed:   return "\(consumed)%"
        case .timeToReset:       return time
        case .combined:          return "\(remaining)% · \(time)"
        case .combinedConsumed:  return "\(consumed)% · \(time)"
        case .iconOnly:          return nil
        }
    }
}
