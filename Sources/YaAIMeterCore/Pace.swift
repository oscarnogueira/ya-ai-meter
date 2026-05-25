import Foundation

public func computePace(sevenDayUtilization: Double, resetsAt: Date, now: Date) -> Pace? {
    let week: TimeInterval = 604_800   // invariant: weekly window is exactly 7 days
    let windowStart = resetsAt.addingTimeInterval(-week)
    let fraction = now.timeIntervalSince(windowStart) / week
    guard fraction >= 0.05, fraction <= 0.95 else { return nil }
    let expected = fraction * 100
    let diff = sevenDayUtilization - expected
    if diff > 5 { return .ahead(diff) }
    if diff < -5 { return .headroom(-diff) }
    return .onTrack
}
