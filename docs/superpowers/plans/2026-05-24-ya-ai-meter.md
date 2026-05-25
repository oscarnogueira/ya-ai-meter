# ya-ai-meter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A lightweight macOS menu bar app that shows Claude subscription usage (5h session %, 7-day weekly %, extra-usage cost, pace) read from the Anthropic OAuth usage endpoint.

**Architecture:** A SwiftPM package with two targets. `YaAIMeterCore` (library) holds all testable logic — models, credential parsing, the usage provider, pace calculation, and formatting — and is driven entirely by `swift test`. `YaAIMeter` (executable) holds the SwiftUI `MenuBarExtra` UI and the `Store` wiring. A `UsageProvider` protocol keeps Claude isolated so other services can be added later without refactoring.

**Tech Stack:** Swift 6.3, SwiftUI `MenuBarExtra` (macOS 13+), Foundation `URLSession`, Security framework (Keychain). No external dependencies. Tests use `URLProtocol` mock + injected clock + a fake credential store.

**Reference spec:** `docs/superpowers/specs/2026-05-24-ya-ai-meter-design.md`

---

## File Structure

```
Package.swift
Sources/
  YaAIMeterCore/
    UsageModels.swift          # UsageSnapshot, Window, ExtraUsage, Pace, UsageError
    UsageResponse.swift        # Codable mirror of the API JSON + mapping to UsageSnapshot
    Pace.swift                 # computePace(...) pure function
    Formatting.swift           # remaining %, color buckets, countdown/label helpers
    CredentialStore.swift      # protocol + ClaudeCredentials + parse function + Keychain impl
    UsageProvider.swift        # protocol
    ClaudeOAuthUsageProvider.swift  # Keychain token -> /api/oauth/usage -> UsageSnapshot
    Store.swift                # ObservableObject: refresh, cache, error state
  YaAIMeter/
    YaAIMeterApp.swift         # @main, MenuBarExtra, accessory activation policy
    MenuBarLabelView.swift     # always-visible label
    DropdownView.swift         # popover content (provider sections)
    SettingsView.swift         # menu-bar content choice, refresh interval, token status
Tests/
  YaAIMeterCoreTests/
    Fixtures/                  # *.json API responses
    UsageResponseMappingTests.swift
    PaceTests.swift
    FormattingTests.swift
    CredentialParsingTests.swift
    ClaudeOAuthUsageProviderTests.swift
    StoreTests.swift
    MockURLProtocol.swift      # test helper
```

**Responsibilities:** Core target is pure-logic and UI-free so it runs under `swift test` with no app host. The executable target only assembles SwiftUI views and owns no business logic. `Store` is the single junction point between providers and UI.

---

## Task 1: Package scaffold

**Files:**
- Create: `Package.swift`
- Create: `Sources/YaAIMeterCore/Placeholder.swift` (temporary, removed in Task 2)
- Create: `Tests/YaAIMeterCoreTests/SmokeTests.swift`

- [ ] **Step 1: Write `Package.swift`**

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ya-ai-meter",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "YaAIMeterCore"),
        .executableTarget(
            name: "YaAIMeter",
            dependencies: ["YaAIMeterCore"]
        ),
        .testTarget(
            name: "YaAIMeterCoreTests",
            dependencies: ["YaAIMeterCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
```

- [ ] **Step 2: Create a temporary placeholder so the targets compile**

`Sources/YaAIMeterCore/Placeholder.swift`:
```swift
enum Placeholder {}
```

Create `Sources/YaAIMeter/main.swift` with `print("ya-ai-meter")` so the executable target has a source file. (Replaced in Task 9.)

Create empty `Tests/YaAIMeterCoreTests/Fixtures/.gitkeep` so the resource copy succeeds.

- [ ] **Step 3: Write a smoke test**

`Tests/YaAIMeterCoreTests/SmokeTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

final class SmokeTests: XCTestCase {
    func test_packageBuilds() { XCTAssertTrue(true) }
}
```

- [ ] **Step 4: Run tests**

Run: `swift test`
Expected: builds and `SmokeTests` passes.

- [ ] **Step 5: Commit**

```bash
git add Package.swift Sources Tests
git commit -m "chore: scaffold SwiftPM package"
```

---

## Task 2: Domain models

**Files:**
- Create: `Sources/YaAIMeterCore/UsageModels.swift`
- Delete: `Sources/YaAIMeterCore/Placeholder.swift`
- Test: covered indirectly by later tasks (these are plain value types)

- [ ] **Step 1: Write the models**

`Sources/YaAIMeterCore/UsageModels.swift`:
```swift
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
```

- [ ] **Step 2: Remove the placeholder**

```bash
rm Sources/YaAIMeterCore/Placeholder.swift
```

- [ ] **Step 3: Build**

Run: `swift build`
Expected: compiles clean.

- [ ] **Step 4: Commit**

```bash
git add Sources/YaAIMeterCore
git commit -m "feat: add usage domain models"
```

---

## Task 3: Pace calculation

**Files:**
- Create: `Sources/YaAIMeterCore/Pace.swift`
- Test: `Tests/YaAIMeterCoreTests/PaceTests.swift`

- [ ] **Step 1: Write the failing tests**

`Tests/YaAIMeterCoreTests/PaceTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

final class PaceTests: XCTestCase {
    private let week: TimeInterval = 604_800

    // resets in `remaining` seconds => windowStart = now - (week - remaining)
    private func now(fractionElapsed f: Double, reset: Date) -> Date {
        reset.addingTimeInterval(-week + f * week)
    }

    func test_nil_whenBeforeFivePercentElapsed() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(computePace(sevenDayUtilization: 50, resetsAt: reset, now: now(fractionElapsed: 0.04, reset: reset)))
    }

    func test_nil_whenAfterNinetyFivePercentElapsed() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(computePace(sevenDayUtilization: 50, resetsAt: reset, now: now(fractionElapsed: 0.96, reset: reset)))
    }

    func test_onTrack_whenWithinFivePoints() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        // 50% elapsed => expected 50; utilization 52 => diff +2 => onTrack
        XCTAssertEqual(computePace(sevenDayUtilization: 52, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .onTrack)
    }

    func test_ahead_whenDiffOverFive() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        // 50% elapsed => expected 50; utilization 70 => diff +20 => ahead(20)
        XCTAssertEqual(computePace(sevenDayUtilization: 70, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .ahead(20))
    }

    func test_headroom_whenDiffUnderMinusFive() {
        let reset = Date(timeIntervalSince1970: 1_000_000)
        // 50% elapsed => expected 50; utilization 30 => diff -20 => headroom(20)
        XCTAssertEqual(computePace(sevenDayUtilization: 30, resetsAt: reset, now: now(fractionElapsed: 0.5, reset: reset)), .headroom(20))
    }
}
```

- [ ] **Step 2: Run to verify failure**

Run: `swift test --filter PaceTests`
Expected: FAIL — `computePace` not defined.

- [ ] **Step 3: Implement**

`Sources/YaAIMeterCore/Pace.swift`:
```swift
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
```

- [ ] **Step 4: Run to verify pass**

Run: `swift test --filter PaceTests`
Expected: PASS (5 tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/YaAIMeterCore/Pace.swift Tests/YaAIMeterCoreTests/PaceTests.swift
git commit -m "feat: add pace calculation with boundary guard"
```

---

## Task 4: Formatting helpers

**Files:**
- Create: `Sources/YaAIMeterCore/Formatting.swift`
- Test: `Tests/YaAIMeterCoreTests/FormattingTests.swift`

- [ ] **Step 1: Write the failing tests**

`Tests/YaAIMeterCoreTests/FormattingTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

final class FormattingTests: XCTestCase {
    func test_remainingPercent_roundsToInt() {
        XCTAssertEqual(sessionRemaining(utilization: 33.4), 67)
        XCTAssertEqual(sessionRemaining(utilization: 0), 100)
        XCTAssertEqual(sessionRemaining(utilization: 100), 0)
    }

    func test_color_buckets_byRemaining() {
        XCTAssertEqual(usageColor(remaining: 50), .green)   // >= 50 green
        XCTAssertEqual(usageColor(remaining: 49.9), .yellow)
        XCTAssertEqual(usageColor(remaining: 20), .yellow)  // 20..<50 yellow
        XCTAssertEqual(usageColor(remaining: 19.9), .red)   // < 20 red
    }

    func test_countdown_formatsHoursAndMinutes() {
        XCTAssertEqual(countdownString(seconds: 2 * 3600 + 14 * 60), "2h14")
        XCTAssertEqual(countdownString(seconds: 3 * 86400 + 4 * 3600), "3d 4h")
        XCTAssertEqual(countdownString(seconds: -10), "now")
    }
}
```

- [ ] **Step 2: Run to verify failure**

Run: `swift test --filter FormattingTests`
Expected: FAIL — symbols not defined.

- [ ] **Step 3: Implement**

`Sources/YaAIMeterCore/Formatting.swift`:
```swift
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

/// Compact countdown: "<2h14" under a day, "3d 4h" for a day or more, "now" if elapsed.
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
```

- [ ] **Step 4: Run to verify pass**

Run: `swift test --filter FormattingTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/YaAIMeterCore/Formatting.swift Tests/YaAIMeterCoreTests/FormattingTests.swift
git commit -m "feat: add formatting helpers (remaining %, color, countdown)"
```

---

## Task 5: API response decoding & mapping

**Files:**
- Create: `Sources/YaAIMeterCore/UsageResponse.swift`
- Test: `Tests/YaAIMeterCoreTests/UsageResponseMappingTests.swift`
- Fixtures: `Tests/YaAIMeterCoreTests/Fixtures/{normal,extra_disabled,extra_no_limit,missing_seven_day,null_resets_at,error_expired}.json`

- [ ] **Step 1: Create fixtures**

`Fixtures/normal.json`:
```json
{
  "five_hour": { "utilization": 33, "resets_at": "2026-05-24T18:40:00Z" },
  "seven_day": { "utilization": 81, "resets_at": "2026-05-27T10:00:00Z" },
  "extra_usage": { "is_enabled": true, "monthly_limit": 5000, "used_credits": 1240, "utilization": 24.8 }
}
```

`Fixtures/extra_disabled.json`:
```json
{
  "five_hour": { "utilization": 10, "resets_at": "2026-05-24T18:40:00Z" },
  "seven_day": { "utilization": 20, "resets_at": "2026-05-27T10:00:00Z" },
  "extra_usage": { "is_enabled": false, "monthly_limit": 0, "used_credits": 0, "utilization": 0 }
}
```

`Fixtures/extra_no_limit.json`:
```json
{
  "five_hour": { "utilization": 10, "resets_at": "2026-05-24T18:40:00Z" },
  "seven_day": { "utilization": 20, "resets_at": "2026-05-27T10:00:00Z" },
  "extra_usage": { "is_enabled": true, "monthly_limit": 0, "used_credits": 350, "utilization": 0 }
}
```

`Fixtures/missing_seven_day.json`:
```json
{ "five_hour": { "utilization": 10, "resets_at": "2026-05-24T18:40:00Z" } }
```

`Fixtures/null_resets_at.json` (window present but `resets_at` is null):
```json
{ "five_hour": { "utilization": 10, "resets_at": null }, "seven_day": { "utilization": 20, "resets_at": "2026-05-27T10:00:00Z" } }
```

`Fixtures/error_expired.json`:
```json
{ "error": { "message": "OAuth token expired" } }
```

- [ ] **Step 2: Write the failing tests**

`Tests/YaAIMeterCoreTests/UsageResponseMappingTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

final class UsageResponseMappingTests: XCTestCase {
    private func load(_ name: String) throws -> Data {
        let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
        return try Data(contentsOf: url)
    }

    private let fixedNow = ISO8601DateFormatter().date(from: "2026-05-25T22:00:00Z")!

    func test_normal_mapsAllSections() throws {
        let snap = try UsageResponse.decode(try load("normal")).toSnapshot(now: fixedNow)
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(snap.sevenDay?.utilization, 81)
        XCTAssertEqual(snap.extraUsage?.usedDollars, 12.40)
        XCTAssertEqual(snap.extraUsage?.limitDollars, 50.0)
        XCTAssertNotNil(snap.pace)   // ~79% elapsed, within guard => pace computed
    }

    func test_extraDisabled_yieldsNilExtra() throws {
        let snap = try UsageResponse.decode(try load("extra_disabled")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.extraUsage)
    }

    func test_extraEnabledNoLimit_yieldsNilLimit() throws {
        let snap = try UsageResponse.decode(try load("extra_no_limit")).toSnapshot(now: fixedNow)
        XCTAssertEqual(snap.extraUsage?.usedDollars, 3.50)
        XCTAssertNil(snap.extraUsage?.limitDollars)
    }

    func test_missingSevenDay_yieldsNilWindowAndNilPace() throws {
        let snap = try UsageResponse.decode(try load("missing_seven_day")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.sevenDay)
        XCTAssertNil(snap.pace)
        XCTAssertNotNil(snap.fiveHour)
    }

    func test_nullResetsAt_yieldsNilWindow() throws {
        let snap = try UsageResponse.decode(try load("null_resets_at")).toSnapshot(now: fixedNow)
        XCTAssertNil(snap.fiveHour)        // resets_at null => window dropped
        XCTAssertNotNil(snap.sevenDay)     // sibling window still maps
    }

    func test_errorBody_isDetected() throws {
        let resp = try UsageResponse.decode(try load("error_expired"))
        XCTAssertTrue(resp.indicatesExpiredToken)
    }

    func test_malformedBody_throwsBadResponse() {
        XCTAssertThrowsError(try UsageResponse.decode(Data("not json".utf8))) { error in
            XCTAssertEqual(error as? UsageError, .badResponse)
        }
    }
}
```

- [ ] **Step 3: Run to verify failure**

Run: `swift test --filter UsageResponseMappingTests`
Expected: FAIL — `UsageResponse` not defined.

- [ ] **Step 4: Implement**

`Sources/YaAIMeterCore/UsageResponse.swift`:
```swift
import Foundation

struct UsageResponse: Decodable {
    struct Window: Decodable { let utilization: Double?; let resets_at: String? }
    struct Extra: Decodable {
        let is_enabled: Bool?
        let monthly_limit: Double?   // cents
        let used_credits: Double?    // cents
        let utilization: Double?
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

    func toSnapshot(now: Date) -> UsageSnapshot {
        let iso = ISO8601DateFormatter()
        func window(_ w: Window?) -> UsageSnapshot.Window? {
            guard let w, let util = w.utilization,
                  let raw = w.resets_at, let date = iso.date(from: raw) else { return nil }
            return .init(utilization: util, resetsAt: date)
        }
        let seven = window(seven_day)
        let extra: ExtraUsage? = {
            guard let e = extra_usage, e.is_enabled == true else { return nil }
            let limitCents = e.monthly_limit ?? 0
            return ExtraUsage(
                usedDollars: (e.used_credits ?? 0) / 100,
                limitDollars: limitCents > 0 ? limitCents / 100 : nil,
                utilization: e.utilization ?? 0
            )
        }()
        let pace = seven.flatMap {
            computePace(sevenDayUtilization: $0.utilization, resetsAt: $0.resetsAt, now: now)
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
```

- [ ] **Step 5: Run to verify pass**

Run: `swift test --filter UsageResponseMappingTests`
Expected: PASS (7 tests).

- [ ] **Step 6: Commit**

```bash
git add Sources/YaAIMeterCore/UsageResponse.swift Tests/YaAIMeterCoreTests
git commit -m "feat: decode and map API usage response"
```

---

## Task 6: Credential parsing & store

**Files:**
- Create: `Sources/YaAIMeterCore/CredentialStore.swift`
- Test: `Tests/YaAIMeterCoreTests/CredentialParsingTests.swift`

Note: parsing of the credentials JSON is pure and unit-tested. The actual Keychain read (`SecItemCopyMatching`) is thin and verified manually in Task 11.

- [ ] **Step 1: Write the failing tests**

`Tests/YaAIMeterCoreTests/CredentialParsingTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

final class CredentialParsingTests: XCTestCase {
    func test_parsesTokenAndExpiry() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"abc","expiresAt":1764000000000}}"#
        let creds = try parseClaudeCredentials(Data(json.utf8))
        XCTAssertEqual(creds.accessToken, "abc")
        XCTAssertEqual(creds.expiresAt, Date(timeIntervalSince1970: 1_764_000_000))
    }

    func test_parsesWithoutExpiry() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"abc"}}"#
        let creds = try parseClaudeCredentials(Data(json.utf8))
        XCTAssertEqual(creds.accessToken, "abc")
        XCTAssertNil(creds.expiresAt)
    }

    func test_missingToken_throwsNotLoggedIn() {
        let json = #"{"claudeAiOauth":{}}"#
        XCTAssertThrowsError(try parseClaudeCredentials(Data(json.utf8))) {
            XCTAssertEqual($0 as? UsageError, .notLoggedIn)
        }
    }
}
```

- [ ] **Step 2: Run to verify failure**

Run: `swift test --filter CredentialParsingTests`
Expected: FAIL — symbols not defined.

- [ ] **Step 3: Implement**

`Sources/YaAIMeterCore/CredentialStore.swift`:
```swift
import Foundation

public struct ClaudeCredentials: Equatable, Sendable {
    public let accessToken: String
    public let expiresAt: Date?
}

public protocol CredentialStore: Sendable {
    func read() throws -> ClaudeCredentials
}

/// Parses the JSON stored under the `Claude Code-credentials` Keychain item.
/// `expiresAt` is epoch milliseconds when present.
public func parseClaudeCredentials(_ data: Data) throws -> ClaudeCredentials {
    guard
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let oauth = root["claudeAiOauth"] as? [String: Any],
        let token = oauth["accessToken"] as? String, !token.isEmpty
    else { throw UsageError.notLoggedIn }

    var expiry: Date?
    if let ms = oauth["expiresAt"] as? Double {
        expiry = Date(timeIntervalSince1970: ms / 1000)
    } else if let ms = oauth["expiresAt"] as? Int {
        expiry = Date(timeIntervalSince1970: Double(ms) / 1000)
    }
    return ClaudeCredentials(accessToken: token, expiresAt: expiry)
}

/// Reads service "Claude Code-credentials" from the login keychain.
public struct KeychainCredentialStore: CredentialStore {
    public init() {}
    public func read() throws -> ClaudeCredentials {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            throw UsageError.notLoggedIn
        }
        return try parseClaudeCredentials(data)
    }
}
```

- [ ] **Step 4: Run to verify pass**

Run: `swift test --filter CredentialParsingTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add Sources/YaAIMeterCore/CredentialStore.swift Tests/YaAIMeterCoreTests/CredentialParsingTests.swift
git commit -m "feat: add credential parsing and keychain store"
```

---

## Task 7: Usage provider (endpoint client)

**Files:**
- Create: `Sources/YaAIMeterCore/UsageProvider.swift`
- Create: `Sources/YaAIMeterCore/ClaudeOAuthUsageProvider.swift`
- Test: `Tests/YaAIMeterCoreTests/ClaudeOAuthUsageProviderTests.swift`
- Test helper: `Tests/YaAIMeterCoreTests/MockURLProtocol.swift`

- [ ] **Step 1: Write the mock URLProtocol helper**

`Tests/YaAIMeterCoreTests/MockURLProtocol.swift`:
```swift
import Foundation

final class MockURLProtocol: URLProtocol {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let handler = Self.handler else { fatalError("no handler") }
        let (response, data) = handler(request)
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    static func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }
}
```

- [ ] **Step 2: Write the failing tests**

`Tests/YaAIMeterCoreTests/ClaudeOAuthUsageProviderTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

private struct FakeStore: CredentialStore {
    var creds: Result<ClaudeCredentials, Error>
    func read() throws -> ClaudeCredentials { try creds.get() }
}

final class ClaudeOAuthUsageProviderTests: XCTestCase {
    private let now = ISO8601DateFormatter().date(from: "2026-05-25T22:00:00Z")!

    private func provider(store: CredentialStore) -> ClaudeOAuthUsageProvider {
        ClaudeOAuthUsageProvider(session: MockURLProtocol.session(), store: store, now: { self.now })
    }

    private func http(_ code: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://api.anthropic.com")!, statusCode: code, httpVersion: nil, headerFields: nil)!
    }

    func test_success_returnsSnapshotWithAuthHeaders() async throws {
        var captured: URLRequest?
        MockURLProtocol.handler = { req in
            captured = req
            let body = #"{"five_hour":{"utilization":33,"resets_at":"2026-05-24T18:40:00Z"}}"#
            return (self.http(200), Data(body.utf8))
        }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        let snap = try await p.fetch()
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(captured?.value(forHTTPHeaderField: "Authorization"), "Bearer tok")
        XCTAssertEqual(captured?.value(forHTTPHeaderField: "anthropic-beta"), "oauth-2025-04-20")
    }

    func test_localExpiry_throwsTokenExpiredWithoutNetwork() async {
        MockURLProtocol.handler = { _ in XCTFail("should not call network"); return (self.http(200), Data()) }
        let past = self.now.addingTimeInterval(-60)
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: past))))
        await assertThrows(p, .tokenExpired)
    }

    func test_http401_throwsTokenExpired() async {
        MockURLProtocol.handler = { _ in (self.http(401), Data("{}".utf8)) }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        await assertThrows(p, .tokenExpired)
    }

    func test_errorBodyExpired_throwsTokenExpired() async {
        MockURLProtocol.handler = { _ in (self.http(200), Data(#"{"error":{"message":"expired"}}"#.utf8)) }
        let p = provider(store: FakeStore(creds: .success(.init(accessToken: "tok", expiresAt: nil))))
        await assertThrows(p, .tokenExpired)
    }

    func test_notLoggedIn_propagates() async {
        let p = provider(store: FakeStore(creds: .failure(UsageError.notLoggedIn)))
        await assertThrows(p, .notLoggedIn)
    }

    private func assertThrows(_ p: ClaudeOAuthUsageProvider, _ expected: UsageError) async {
        do { _ = try await p.fetch(); XCTFail("expected throw") }
        catch { XCTAssertEqual(error as? UsageError, expected) }
    }
}
```

- [ ] **Step 3: Run to verify failure**

Run: `swift test --filter ClaudeOAuthUsageProviderTests`
Expected: FAIL — types not defined.

- [ ] **Step 4: Implement protocol and provider**

`Sources/YaAIMeterCore/UsageProvider.swift`:
```swift
import Foundation

public enum ProviderID: String, Sendable { case claude }

public protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    func fetch() async throws -> UsageSnapshot
}
```

`Sources/YaAIMeterCore/ClaudeOAuthUsageProvider.swift`:
```swift
import Foundation

public struct ClaudeOAuthUsageProvider: UsageProvider {
    public let id: ProviderID = .claude
    private let session: URLSession
    private let store: CredentialStore
    private let now: @Sendable () -> Date
    private let endpoint = URL(string: "https://api.anthropic.com/api/oauth/usage")!

    public init(session: URLSession = .shared,
                store: CredentialStore = KeychainCredentialStore(),
                now: @escaping @Sendable () -> Date = { Date() }) {
        self.session = session
        self.store = store
        self.now = now
    }

    public func fetch() async throws -> UsageSnapshot {
        let creds = try store.read()
        if let exp = creds.expiresAt, exp <= now() { throw UsageError.tokenExpired }

        var request = URLRequest(url: endpoint)
        request.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("claude-code/2.0.32", forHTTPHeaderField: "User-Agent")

        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) }
        catch { throw UsageError.network }

        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 { throw UsageError.tokenExpired }
            guard (200..<300).contains(http.statusCode) else { throw UsageError.network }
        }

        let parsed = try UsageResponse.decode(data)
        if parsed.indicatesExpiredToken { throw UsageError.tokenExpired }
        return parsed.toSnapshot(now: now())
    }
}
```

- [ ] **Step 5: Run to verify pass**

Run: `swift test --filter ClaudeOAuthUsageProviderTests`
Expected: PASS (5 tests).

- [ ] **Step 6: Commit**

```bash
git add Sources/YaAIMeterCore/UsageProvider.swift Sources/YaAIMeterCore/ClaudeOAuthUsageProvider.swift Tests/YaAIMeterCoreTests/ClaudeOAuthUsageProviderTests.swift Tests/YaAIMeterCoreTests/MockURLProtocol.swift
git commit -m "feat: add Claude OAuth usage provider"
```

---

## Task 8: Store (state, cache, refresh)

**Files:**
- Create: `Sources/YaAIMeterCore/Store.swift`
- Test: `Tests/YaAIMeterCoreTests/StoreTests.swift`

- [ ] **Step 1: Write the failing tests**

`Tests/YaAIMeterCoreTests/StoreTests.swift`:
```swift
import XCTest
@testable import YaAIMeterCore

// nonisolated free helper so closures don't capture MainActor state
private func makeSnapshot() -> UsageSnapshot {
    UsageSnapshot(fiveHour: .init(utilization: 33, resetsAt: .distantFuture),
                  sevenDay: nil, extraUsage: nil, pace: nil, fetchedAt: Date())
}

// Sendable, mutable-across-tasks flag to drive failure without capturing a `var`
private actor Flag {
    private var value: Bool
    init(_ v: Bool) { value = v }
    func set(_ v: Bool) { value = v }
    func get() -> Bool { value }
}

private struct StubProvider: UsageProvider {
    let id: ProviderID = .claude
    let result: @Sendable () async throws -> UsageSnapshot
    func fetch() async throws -> UsageSnapshot { try await result() }
}

@MainActor
final class StoreTests: XCTestCase {
    func test_refresh_success_setsLoadedState() async {
        let store = Store(provider: StubProvider { makeSnapshot() })
        await store.refresh()
        guard case .loaded(let snap) = store.state else { return XCTFail("expected loaded") }
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
    }

    func test_refresh_failure_keepsLastGoodAndSetsError() async {
        let flag = Flag(false)
        let store = Store(provider: StubProvider {
            if await flag.get() { throw UsageError.network }
            return makeSnapshot()
        })
        await store.refresh()                 // succeeds -> cache
        await flag.set(true)
        await store.refresh()                 // fails -> keep cache + error
        guard case .loaded(let snap) = store.state else { return XCTFail("expected cached loaded") }
        XCTAssertEqual(snap.fiveHour?.utilization, 33)
        XCTAssertEqual(store.lastError, .network)
    }

    func test_refresh_tokenExpired_setsTokenExpiredState() async {
        let store = Store(provider: StubProvider { throw UsageError.tokenExpired })
        await store.refresh()
        XCTAssertEqual(store.lastError, .tokenExpired)
    }
}
```

- [ ] **Step 2: Run to verify failure**

Run: `swift test --filter StoreTests`
Expected: FAIL — `Store` not defined.

- [ ] **Step 3: Implement**

`Sources/YaAIMeterCore/Store.swift`:
```swift
import Foundation
import Combine

@MainActor
public final class Store: ObservableObject {
    public enum State: Equatable {
        case idle
        case loading
        case loaded(UsageSnapshot)
    }

    @Published public private(set) var state: State = .idle
    @Published public private(set) var lastError: UsageError?

    private let provider: UsageProvider

    public init(provider: UsageProvider) {
        self.provider = provider
    }

    public func refresh() async {
        if case .loaded = state {} else { state = .loading }
        do {
            let snap = try await provider.fetch()
            state = .loaded(snap)
            lastError = nil
        } catch {
            lastError = (error as? UsageError) ?? .network
            // keep last good snapshot if we have one; otherwise stay idle
            if case .loading = state { state = .idle }
        }
    }
}
```

- [ ] **Step 4: Run to verify pass**

Run: `swift test --filter StoreTests`
Expected: PASS (3 tests).

- [ ] **Step 5: Run the full suite**

Run: `swift test`
Expected: all tests pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/YaAIMeterCore/Store.swift Tests/YaAIMeterCoreTests/StoreTests.swift
git commit -m "feat: add Store with cache and error handling"
```

---

## Task 9: App shell & menu bar label

**Files:**
- Delete: `Sources/YaAIMeter/main.swift`
- Create: `Sources/YaAIMeter/YaAIMeterApp.swift`
- Create: `Sources/YaAIMeter/MenuBarLabelView.swift`

UI tasks are not unit-tested via CLI (no app host); each ends with a build + manual launch check.

- [ ] **Step 1: Add the menu-bar content preference**

`Sources/YaAIMeter/YaAIMeterApp.swift` (preference enum + app entry):
```swift
import SwiftUI
import YaAIMeterCore

enum MenuBarContent: String, CaseIterable, Identifiable {
    case percentRemaining, timeToReset, combined, iconOnly
    var id: String { rawValue }
    var label: String {
        switch self {
        case .percentRemaining: return "% remaining"
        case .timeToReset: return "Time to reset"
        case .combined: return "% + time"
        case .iconOnly: return "Icon only"
        }
    }
}

@main
struct YaAIMeterApp: App {
    @StateObject private var store = Store(provider: ClaudeOAuthUsageProvider())
    @AppStorage("menuBarContent") private var menuBarContentRaw = MenuBarContent.percentRemaining.rawValue

    init() { NSApplication.shared.setActivationPolicy(.accessory) }

    var body: some Scene {
        MenuBarExtra {
            DropdownView(store: store)
        } label: {
            MenuBarLabelView(store: store,
                             content: MenuBarContent(rawValue: menuBarContentRaw) ?? .percentRemaining)
        }
        .menuBarExtraStyle(.window)

        Settings { SettingsView(store: store) }
    }
}
```

- [ ] **Step 2: Implement the label view**

`Sources/YaAIMeter/MenuBarLabelView.swift`:
```swift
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
```

- [ ] **Step 3: Remove the placeholder main**

```bash
rm Sources/YaAIMeter/main.swift
```

- [ ] **Step 4: Build and launch**

Run: `swift build`
Then: `swift run YaAIMeter &` — confirm an icon/label appears in the menu bar, then quit the process.
Expected: builds; a menu-bar item appears (it will read real Keychain usage if you are logged into Claude Code, otherwise show the fallback icon).

- [ ] **Step 5: Commit**

```bash
git add Sources/YaAIMeter
git commit -m "feat: add app shell and menu bar label"
```

---

## Task 10: Dropdown & settings views

**Files:**
- Create: `Sources/YaAIMeter/DropdownView.swift`
- Create: `Sources/YaAIMeter/SettingsView.swift`

- [ ] **Step 1: Implement the dropdown**

`Sources/YaAIMeter/DropdownView.swift`:
```swift
import SwiftUI
import AppKit
import YaAIMeterCore

struct DropdownView: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if snapshot == nil, store.lastError == nil {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                content
            }
            if let err = store.lastError { errorBanner(err) }
            Divider()
            HStack {
                Button("Settings") { openSettingsWindow() }
                Spacer()
                Button("Refresh") { Task { await store.refresh() } }
            }
        }
        .padding(12)
        .frame(width: 280)
        .task { await store.refresh() }
    }

    private var snapshot: UsageSnapshot? {
        if case .loaded(let s) = store.state { return s }
        return nil
    }

    // TimelineView re-renders every 30s while the popover is open (and stops when it
    // closes), so the "Resets in …" countdowns advance without re-fetching — the 30s
    // countdown timer the spec requires, with near-zero idle cost.
    @ViewBuilder private var content: some View {
        if let snap = snapshot {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                VStack(alignment: .leading, spacing: 12) {
                    if let w = snap.fiveHour { section("Session 5h", utilization: w.utilization, reset: w.resetsAt, now: ctx.date) }
                    if let w = snap.sevenDay {
                        section("Weekly (7d)", utilization: w.utilization, reset: w.resetsAt, now: ctx.date)
                        if let pace = snap.pace { Text("Pace: \(paceText(pace))").font(.caption) }
                    }
                    if let extra = snap.extraUsage { extraSection(extra) }
                    Text("Updated \(snap.fetchedAt, style: .relative) ago").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func section(_ title: String, utilization: Double, reset: Date, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack { Text(title).bold(); Spacer(); Text("\(Int(utilization))%") }
            ProgressView(value: min(utilization, 100), total: 100)
            Text("Resets in \(countdownString(seconds: reset.timeIntervalSince(now)))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private func extraSection(_ e: ExtraUsage) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Extra usage").bold(); Spacer()
                Text(String(format: "$%.2f", e.usedDollars))
            }
            if let limit = e.limitDollars {
                Text(String(format: "of $%.2f", limit)).font(.caption).foregroundStyle(.secondary)
                ProgressView(value: min(e.utilization, 100), total: 100)
            }
        }
    }

    private func errorBanner(_ err: UsageError) -> some View {
        let msg: String
        switch err {
        case .notLoggedIn: msg = "Log in to Claude Code"
        case .tokenExpired: msg = "Token expired — run `claude login`"
        case .network: msg = "Network error (showing last data)"
        case .badResponse: msg = "Unexpected response (showing last data)"
        }
        return Text(msg).font(.caption).foregroundStyle(.orange)
    }

    private func paceText(_ p: Pace) -> String {
        switch p {
        case .ahead(let d): return String(format: "AHEAD by %.0f%%", d)
        case .onTrack: return "ON TRACK"
        case .headroom(let d): return String(format: "HEADROOM %.0f%%", d)
        }
    }

    // SettingsLink is macOS 14+; use the AppKit action for macOS 13+ compatibility.
    private func openSettingsWindow() {
        let selector = if #available(macOS 14, *) {
            Selector(("showSettingsWindow:"))
        } else {
            Selector(("showPreferencesWindow:"))
        }
        NSApp.sendAction(selector, to: nil, from: nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}
```

- [ ] **Step 2: Implement settings**

`Sources/YaAIMeter/SettingsView.swift`:
```swift
import SwiftUI
import ServiceManagement
import YaAIMeterCore

struct SettingsView: View {
    @ObservedObject var store: Store
    @AppStorage("menuBarContent") private var menuBarContentRaw = MenuBarContent.percentRemaining.rawValue
    @AppStorage("refreshSeconds") private var refreshSeconds = 90.0
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)

    var body: some View {
        Form {
            Picker("Menu bar shows", selection: $menuBarContentRaw) {
                ForEach(MenuBarContent.allCases) { Text($0.label).tag($0.rawValue) }
            }
            Slider(value: $refreshSeconds, in: 30...600, step: 30) {
                Text("Refresh interval: \(Int(refreshSeconds))s")
            }
            Toggle("Launch at login", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                }
            LabeledContent("Token") { Text(tokenStatus) }
        }
        .padding(20)
        .frame(width: 360)
    }

    private var tokenStatus: String {
        switch store.lastError {
        case .notLoggedIn: return "Not logged in"
        case .tokenExpired: return "Expired — run `claude login`"
        default: return "OK"
        }
    }
}
```

> **Note:** `SMAppService.mainApp` only registers successfully when the executable
> runs as a proper `.app` bundle (see Task 12 packaging). Under `swift run` during
> development the toggle is shown but `register()` may no-op/throw — that is expected
> until the app is packaged.

- [ ] **Step 3: Build and launch**

Run: `swift build && swift run YaAIMeter &`
Click the menu-bar item. Expected: dropdown renders sections for whichever windows the API returns; the Settings button opens the Settings window. Quit the process when done.

- [ ] **Step 4: Commit**

```bash
git add Sources/YaAIMeter
git commit -m "feat: add dropdown and settings views"
```

---

## Task 11: Refresh timer & manual end-to-end verification

**Files:**
- Modify: `Sources/YaAIMeter/YaAIMeterApp.swift`

- [ ] **Step 1: Add periodic fetch loop**

The 30s countdown re-render is already handled by the `TimelineView` added in Task 10. This step adds the *data fetch* loop driven by the stored interval. Replace the `.task { await store.refresh() }` modifier on `DropdownView`'s body with:

```swift
.task(id: "refresh-loop") {
    await store.refresh()
    while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(refreshSeconds))
        await store.refresh()
    }
}
```

Add `@AppStorage("refreshSeconds") private var refreshSeconds = 90.0` to `DropdownView`. (SwiftUI cancels the `.task` when the popover closes, so the loop is suspended while hidden — satisfying the "near-zero idle CPU" goal.)

- [ ] **Step 2: Build**

Run: `swift build`
Expected: compiles clean.

- [ ] **Step 3: Manual end-to-end checklist** (requires being logged into Claude Code)

Run: `swift run YaAIMeter &`
Verify:
- [ ] Menu-bar label shows `<N>%` matching your real session remaining.
- [ ] Dropdown shows Session 5h, Weekly 7d (with Pace when in the guarded window), and Extra usage only if enabled on your account.
- [ ] Changing "Menu bar shows" in Settings updates the label.
- [ ] Temporarily renaming the Keychain item (or testing on a logged-out machine) shows the "Log in to Claude Code" state without crashing. (Optional/destructive — skip if unsure.)

Quit the process when done.

- [ ] **Step 4: Run full test suite once more**

Run: `swift test`
Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add Sources/YaAIMeter
git commit -m "feat: add periodic refresh loop"
```

---

## Task 12: README & .app packaging

**Files:**
- Create: `README.md`
- Create: `scripts/package_app.sh`
- Create: `Resources/Info.plist`

- [ ] **Step 1: Add an Info.plist for the bundle**

`Resources/Info.plist` with `LSUIElement` = `true` (no Dock icon), `CFBundleIdentifier`,
`CFBundleName`, `CFBundleExecutable` = `YaAIMeter`, `LSMinimumSystemVersion` = `13.0`.

- [ ] **Step 2: Add a packaging script**

`scripts/package_app.sh`: `swift build -c release`, then assemble
`YaAIMeter.app/Contents/{MacOS,Info.plist}` by copying the release binary into
`MacOS/` and the plist into `Contents/`. This `.app` is what enables
`SMAppService` (launch at login) and a stable bundle identity.

- [ ] **Step 3: Write the README**

Document: what the app does, that it requires being logged into Claude Code
(`claude login`); dev run (`swift run YaAIMeter`); release packaging
(`scripts/package_app.sh` → `YaAIMeter.app`); the note that launch-at-login needs
the packaged `.app`; a note that the OAuth usage endpoint is unofficial/beta. Mention
the provider abstraction as the extension point for future services (OpenAI, etc.).

- [ ] **Step 4: Verify the packaged app**

Run: `bash scripts/package_app.sh && open YaAIMeter.app`
Expected: menu-bar item appears, no Dock icon; toggling "Launch at login" in Settings
now succeeds.

- [ ] **Step 5: Commit**

```bash
git add README.md scripts Resources
git commit -m "docs: add README and .app packaging"
```

---

## Notes for the implementer

- **TDD order matters:** every Core task writes the test first, watches it fail, then implements. UI tasks (9–11) cannot be unit-tested headless — they end in a build + manual launch instead.
- **Sendable/concurrency:** the project targets Swift 6 strict concurrency. Types are marked `Sendable` and `Store` is `@MainActor`. If the toolchain flags a concurrency warning, prefer satisfying it over disabling checking.
- **Keychain access on first run** may prompt for permission to read the `Claude Code-credentials` item — that is expected; click Allow.
- **Endpoint is unofficial.** If the response shape changes, the mapping in `UsageResponse.toSnapshot` and the fixtures are the single place to update.
- **YAGNI:** do not add OpenAI, Admin API, per-model breakdown, or log parsing — all explicitly out of scope for v1.
