import Foundation

public enum UsageColor: Equatable, Sendable { case green, yellow, red }

public func sessionRemaining(utilization: Double) -> Int {
    Int((100 - utilization).rounded())
}

public func usageColor(remaining: Double) -> UsageColor {
    if remaining >= 50 { return .green }
    if remaining >= 20 { return .yellow }
    return .red
}

/// Formats a monetary amount with the given ISO currency code (e.g. "USD", "BRL"),
/// falling back to USD when the code is missing.
public func formatCurrency(_ amount: Double, code: String?) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.currencyCode = code ?? "USD"
    return f.string(from: NSNumber(value: amount)) ?? String(format: "%.2f", amount)
}

/// Compact countdown: "2h14" under a day, "3d 4h" for a day or more, "now" if elapsed.
public func countdownString(seconds: TimeInterval) -> String {
    if seconds <= 0 { return "now" }
    let total = Int(seconds)
    let days = total / 86_400
    if days >= 1 {
        let hours = (total % 86_400) / 3_600
        return "\(days)d \(hours)h"
    }
    let hours = total / 3_600
    let minutes = (total % 3_600) / 60
    return "\(hours)h\(String(format: "%02d", minutes))"
}
