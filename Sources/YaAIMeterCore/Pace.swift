import Foundation

/// Linear-expected weekly utilization (0...100) for the current point in the 7-day
/// window — i.e. where a perfectly even pace would put you right now.
public func expectedWeeklyUtilization(resetsAt: Date, now: Date) -> Double {
    let week: TimeInterval = 604_800
    let windowStart = resetsAt.addingTimeInterval(-week)
    let fraction = now.timeIntervalSince(windowStart) / week
    return min(max(fraction, 0), 1) * 100
}

/// `threshold` is the symmetric on-track band in percentage points: |diff| within
/// the band reads as on-track. Defaults to 5pp.
public func computePace(sevenDayUtilization: Double, resetsAt: Date, now: Date, threshold: Double = 5) -> Pace? {
    let week: TimeInterval = 604_800   // invariant: weekly window is exactly 7 days
    let windowStart = resetsAt.addingTimeInterval(-week)
    let fraction = now.timeIntervalSince(windowStart) / week
    guard fraction >= 0.05, fraction <= 0.95 else { return nil }
    let expected = fraction * 100
    let diff = sevenDayUtilization - expected
    if diff > threshold { return .ahead(diff) }
    if diff < -threshold { return .headroom(-diff) }
    return .onTrack
}
