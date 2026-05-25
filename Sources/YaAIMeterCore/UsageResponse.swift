import Foundation

struct UsageResponse: Decodable {
    struct Window: Decodable { let utilization: Double?; let resets_at: String? }
    struct Extra: Decodable {
        let is_enabled: Bool?
        let monthly_limit: Double?   // cents
        let used_credits: Double?    // cents
        let utilization: Double?
        let currency: String?        // ISO code, e.g. "USD", "BRL"
    }
    struct ErrorBody: Decodable { let message: String? }

    let five_hour: Window?
    let seven_day: Window?
    let extra_usage: Extra?
    let error: ErrorBody?

    static func decode(_ data: Data) throws -> UsageResponse {
        do { return try JSONDecoder().decode(UsageResponse.self, from: data) }
        catch { throw UsageError.badResponse }
    }

    var indicatesExpiredToken: Bool {
        guard let msg = error?.message?.lowercased() else { return false }
        return msg.contains("expired") || msg.contains("unauthorized")
    }

    func toSnapshot(now: Date, paceThreshold: Double = 5) -> UsageSnapshot {
        func parseISO(_ s: String) -> Date? {
            let withFrac = ISO8601DateFormatter()
            withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = withFrac.date(from: s) { return d }
            let plain = ISO8601DateFormatter()
            plain.formatOptions = [.withInternetDateTime]
            return plain.date(from: s)
        }
        func window(_ w: Window?) -> UsageSnapshot.Window? {
            guard let w, let util = w.utilization,
                  let raw = w.resets_at, let date = parseISO(raw) else { return nil }
            return .init(utilization: util, resetsAt: date)
        }
        let seven = window(seven_day)
        let extra: ExtraUsage? = {
            guard let e = extra_usage, e.is_enabled == true else { return nil }
            let used = (e.used_credits ?? 0) / 100
            let limitCents = e.monthly_limit ?? 0
            let limit = limitCents > 0 ? limitCents / 100 : nil
            // utilization may be null in the payload; derive it from used/limit.
            let util = e.utilization ?? (limit.map { $0 > 0 ? used / $0 * 100 : 0 } ?? 0)
            return ExtraUsage(used: used, limit: limit, utilization: util, currency: e.currency)
        }()
        let pace = seven.flatMap {
            computePace(utilization: $0.utilization, resetsAt: $0.resetsAt, now: now,
                        windowLength: weeklyWindowLength, threshold: paceThreshold)
        }
        return UsageSnapshot(
            fiveHour: window(five_hour),
            sevenDay: seven,
            extraUsage: extra,
            pace: pace,
            fetchedAt: now
        )
    }
}
