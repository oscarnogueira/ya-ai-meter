import SwiftUI
import YaAIMeterCore

private extension Color {
    init(usageColor: UsageColor) {
        switch usageColor {
        case .green:  self = .green
        case .yellow: self = .yellow
        case .red:    self = .red
        }
    }
}

struct MenuBarLabelView: View {
    @ObservedObject var store: Store
    let content: MenuBarContent

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            switch labelText(at: ctx.date) {
            case let text?:
                Text(text)
                    .foregroundStyle(labelColor)
            case nil:
                Image(systemName: "gauge.with.dots.needle.50percent")
            }
        }
    }

    private var fiveHour: UsageSnapshot.Window? {
        if case .loaded(let snap) = store.state { return snap.fiveHour }
        return nil
    }

    private var labelColor: Color {
        guard let w = fiveHour else { return .primary }
        let remaining = 100 - w.utilization
        return Color(usageColor: usageColor(remaining: remaining))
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
