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
        .task { store.startAutoRefresh() }   // drives refresh for the app lifetime
    }

    private var fiveHour: UsageSnapshot.Window? {
        if case .loaded(let snap) = store.state { return snap.fiveHour }
        return nil
    }

    private func labelText(at date: Date) -> String? {
        guard content != .iconOnly, let w = fiveHour else { return nil }
        let pct = sessionRemaining(utilization: w.utilization)
        let time = countdownString(seconds: w.resetsAt.timeIntervalSince(date))
        switch content {
        case .percentRemaining: return "\(pct)%"
        case .timeToReset:      return time
        case .combined:         return "\(pct)% · \(time)"
        case .iconOnly:         return nil
        }
    }
}
