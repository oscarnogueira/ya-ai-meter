import Foundation

public struct UsageSnapshot: Equatable, Sendable {
    public struct Window: Equatable, Sendable {
        public let utilization: Double   // 0...100, percent consumed
        public let resetsAt: Date
        public init(utilization: Double, resetsAt: Date) {
            self.utilization = utilization
            self.resetsAt = resetsAt
        }
    }

    public let fiveHour: Window?
    public let sevenDay: Window?
    public let extraUsage: ExtraUsage?
    public let pace: Pace?
    public let fetchedAt: Date

    public init(fiveHour: Window?, sevenDay: Window?, extraUsage: ExtraUsage?, pace: Pace?, fetchedAt: Date) {
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.extraUsage = extraUsage
        self.pace = pace
        self.fetchedAt = fetchedAt
    }
}

public struct ExtraUsage: Equatable, Sendable {
    public let usedDollars: Double
    public let limitDollars: Double?   // nil when monthly_limit is null/0
    public let utilization: Double     // drives the bar fill when limitDollars != nil
    public init(usedDollars: Double, limitDollars: Double?, utilization: Double) {
        self.usedDollars = usedDollars
        self.limitDollars = limitDollars
        self.utilization = utilization
    }
}

public enum Pace: Equatable, Sendable {
    case ahead(Double)     // percentage points over linear-expected
    case onTrack
    case headroom(Double)  // percentage points under linear-expected
}

public enum UsageError: Error, Equatable {
    case notLoggedIn       // no Keychain credential
    case tokenExpired      // local expiry or HTTP 401 / "expired"/"unauthorized"
    case network           // transport / non-2xx (non-401)
    case badResponse       // could not decode body
}
