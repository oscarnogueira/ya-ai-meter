import Foundation

/// Standard window lengths, in seconds.
public let sessionWindowLength: TimeInterval = 18_000   // 5 hours
public let weeklyWindowLength: TimeInterval = 604_800   // 7 days

/// Linear-expected utilization (0...100) for the current point in a window of the
/// given length — i.e. where a perfectly even pace would put you right now.
public func expectedUtilization(resetsAt: Date, now: Date, windowLength: TimeInterval) -> Double {
    let windowStart = resetsAt.addingTimeInterval(-windowLength)
    let fraction = now.timeIntervalSince(windowStart) / windowLength
    return min(max(fraction, 0), 1) * 100
}

/// Pace for a window of `windowLength`: compares actual `utilization` against the
/// linear-expected pace. `threshold` is the symmetric on-track band in percentage
/// points (default 5pp). Returns nil within the first/last 5% of the window, where
/// the comparison is too noisy to be meaningful.
public func computePace(utilization: Double, resetsAt: Date, now: Date, windowLength: TimeInterval, threshold: Double = 5) -> Pace? {
    let windowStart = resetsAt.addingTimeInterval(-windowLength)
    let fraction = now.timeIntervalSince(windowStart) / windowLength
    guard fraction >= 0.05, fraction <= 0.95 else { return nil }
    let diff = utilization - fraction * 100
    if diff > threshold { return .ahead(diff) }
    if diff < -threshold { return .headroom(-diff) }
    return .onTrack
}
