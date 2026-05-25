import SwiftUI
import AppKit
import YaAIMeterCore

struct MenuBarLabelView: View {
    @ObservedObject var store: Store
    let content: MenuBarContent

    // Render the item as a single NSImage (filling bar + text) so we control the
    // level color — SwiftUI Text in a MenuBarExtra label is forced monochrome and
    // wrapping the label in containers can make it invisible.
    var body: some View {
        Group {
            if let w = fiveHour {
                Image(nsImage: MenuBarIconRenderer.image(
                    text: labelAttributed(at: Date()),
                    consumedFraction: w.utilization / 100,
                    color: levelNSColor))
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

    // Level color by session % remaining (green ≥50, yellow 20–50, red <20).
    private var levelNSColor: NSColor {
        guard let w = fiveHour else { return .labelColor }
        switch usageColor(remaining: 100 - w.utilization) {
        case .green:  return .systemGreen
        case .yellow: return .systemYellow
        case .red:    return .systemRed
        }
    }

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
            lines.append("Extra usage: \(formatCurrency(e.used, code: e.currency))")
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

    // The percentage is colored by usage level; the reset time stays neutral (the
    // standard menu-bar text color). Icon-only returns nil (bar only).
    private func labelAttributed(at date: Date) -> NSAttributedString? {
        guard content != .iconOnly, let w = fiveHour else { return nil }
        let font = NSFont.systemFont(ofSize: 14, weight: .medium)
        let level = levelNSColor
        let neutral = NSColor.labelColor
        func part(_ s: String, _ c: NSColor) -> NSAttributedString {
            NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: c])
        }
        let remaining = sessionRemaining(utilization: w.utilization)
        let consumed = Int(w.utilization.rounded())
        let time = countdownString(seconds: w.resetsAt.timeIntervalSince(date))
        let out = NSMutableAttributedString()
        switch content {
        case .percentRemaining:  out.append(part("\(remaining)%", level))
        case .percentConsumed:   out.append(part("\(consumed)%", level))
        case .timeToReset:       out.append(part(time, neutral))
        case .combined:          out.append(part("\(remaining)%", level)); out.append(part(" · \(time)", neutral))
        case .combinedConsumed:  out.append(part("\(consumed)%", level)); out.append(part(" · \(time)", neutral))
        case .iconOnly:          return nil
        }
        return out
    }
}
