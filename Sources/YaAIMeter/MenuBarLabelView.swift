import SwiftUI
import YaAIMeterCore

struct MenuBarLabelView: View {
    @ObservedObject var store: Store
    let content: MenuBarContent

    var body: some View {
        switch labelText {
        case let text?: Text(text)
        case nil: Image(systemName: "gauge.with.dots.needle.50percent")
        }
    }

    private var fiveHour: UsageSnapshot.Window? {
        if case .loaded(let snap) = store.state { return snap.fiveHour }
        return nil
    }

    private var labelText: String? {
        guard content != .iconOnly, let w = fiveHour else { return nil }
        let pct = sessionRemaining(utilization: w.utilization)
        let time = countdownString(seconds: w.resetsAt.timeIntervalSinceNow)
        switch content {
        case .percentRemaining: return "\(pct)%"
        case .timeToReset: return time
        case .combined: return "\(pct)% · \(time)"
        case .iconOnly: return nil
        }
    }
}
