# ya-ai-meter — Design

**Date:** 2026-05-24
**Status:** Approved

## Summary

A lightweight macOS menu bar app that shows the current AI-service usage quota
and how long until it renews. v1 targets Claude
(Anthropic) subscription usage. The architecture is provider-based so additional
services (OpenAI, Gemini, …) can be added later without refactoring.

Primary goals: **native**, **low footprint**, no external runtime dependencies.

## Decisions

| Topic | Decision |
|-------|----------|
| Platform | macOS 13+ (Ventura), SwiftUI `MenuBarExtra` |
| Language/UI | Swift + SwiftUI, no external deps |
| Distribution | Personal use, local Xcode build (no notarization, no App Store, no sandbox) |
| Session data source | Anthropic OAuth usage endpoint (see below) |
| Cost data (v1) | `extra_usage` from the same endpoint only — no Admin API, no per-model breakdown |
| Secret source | OAuth token read from macOS Keychain (`Claude Code-credentials`) |
| Weekly window | Rolling 7 days (driven by `resets_at` from the API) |
| Menu bar default | `% session remaining`, customizable in Settings |
| Pace indicator | Included |

## Data Source (key finding)

Anthropic exposes a usage endpoint used by Claude Code itself:

```
GET https://api.anthropic.com/api/oauth/usage
Authorization: Bearer <oauth-access-token>
anthropic-beta: oauth-2025-04-20
User-Agent: claude-code/<version>
```

The OAuth access token is read from the macOS Keychain:

- Service: `Claude Code-credentials`
- JSON field: `.claudeAiOauth.accessToken`
- Expiry field (if present): `.claudeAiOauth.expiresAt` — read to detect local
  expiry before calling the API (see Error handling). The app does **not** refresh
  tokens; on expiry it prompts the user to run `claude login`.

This returns the real subscription utilization numbers — no log parsing and no
manual quota-cap configuration required.

### Response shape (fields used)

```jsonc
{
  "five_hour":  { "utilization": <0-100>, "resets_at": "<ISO8601>" },
  "seven_day":  { "utilization": <0-100>, "resets_at": "<ISO8601>" },
  "extra_usage": {
    "is_enabled":    <bool>,
    "monthly_limit": <cents>,
    "used_credits":  <cents>,
    "utilization":   <0-100>
  }
}
```

`extra_usage` cents → dollars (`/100`).

### Caveat

The endpoint is beta / undocumented (`anthropic-beta: oauth-2025-04-20`) and may
change without notice (it is the same one Claude Code uses, which is the rationale
for relying on it — not a stability guarantee). It reads only the user's own usage
with the user's own token (no ToS concern for personal use). **Requirement:** the
app must degrade gracefully if the response shape changes (see Missing/partial
fields and Error handling).

## Architecture

Three isolated layers, no external dependencies:

```
┌─────────────────────────────────────────────┐
│  UI (SwiftUI)                                 │
│  MenuBarExtra label · Dropdown · Settings     │
├─────────────────────────────────────────────┤
│  Store (ObservableObject)                     │
│  observable state, drives refresh, holds cache│
├─────────────────────────────────────────────┤
│  UsageProvider (protocol)                     │
│  ClaudeOAuthUsageProvider:                    │
│    Keychain token → GET /api/oauth/usage      │
├─────────────────────────────────────────────┤
│  Config: UserDefaults (menu prefs, interval)  │
│  Keychain (read-only, Claude Code creds)      │
└─────────────────────────────────────────────┘
```

**Data flow:** Store asks each provider for a snapshot → aggregates → publishes →
UI renders. Providers are independent and unit-testable in isolation.

### Provider abstraction (extensibility)

```swift
protocol UsageProvider {
    var id: ProviderID { get }
    func fetch() async throws -> ProviderSnapshot
}
```

The Store holds `[UsageProvider]` and the dropdown renders a **list** of provider
sections (not hardcoded "Claude"). Adding OpenAI later is additive: a new
`OpenAIUsageProvider`, a new key field in Settings, and the new section renders
automatically. Each provider declares which metrics it exposes (session? weekly?
cost?) and the UI renders only what exists — this covers heterogeneous services.

Designing the Store and dropdown as collections from v1 costs ~zero now and
avoids a refactor later.

## Components

### ClaudeOAuthUsageProvider

- **Does:** reads the Keychain OAuth token, calls `/api/oauth/usage`, maps the
  response to a snapshot.
- **Depends on:** `KeychainReader`, `URLSession`.
- **Out:** `UsageSnapshot`.

```swift
struct UsageSnapshot {
    struct Window { let utilization: Double; let resetsAt: Date }   // 0...100
    let fiveHour: Window?         // nil if field missing/null in response
    let sevenDay: Window?         // nil if field missing/null in response
    let extraUsage: ExtraUsage?   // nil when is_enabled == false
    let pace: Pace?               // derived; nil when sevenDay absent or guard active
    let fetchedAt: Date
}

struct ExtraUsage { let usedDollars: Double; let limitDollars: Double?; let utilization: Double }  // utilization drives the bar fill when limitDollars != nil

enum Pace { case ahead(Double), onTrack, headroom(Double) }   // diff in percentage points
```

**Missing/partial fields.** `fiveHour` and `sevenDay` are optional. If a window is
absent or its `resets_at` is null, that section renders an "unavailable" state and
the menu-bar label falls back to the next available metric (or icon-only if none).
Pace is `nil` when `sevenDay` is absent. A missing window never blocks rendering
the others.

### Pace calculation

**Invariant:** the weekly window length is exactly 7 days (604800 s). `resets_at`
is treated as `windowStart + 7 days`. If a future API change makes the window
length non-constant, this formula must be revisited.

```
windowStart = sevenDay.resetsAt - 7 days
elapsed     = now - windowStart
fraction    = elapsed / 604800            // 0...1
expected    = fraction * 100              // linear %
diff        = sevenDay.utilization - expected
```

**Boundary guard (avoids spurious signals near reset / near end):** pace is `nil`
(not displayed) when `fraction < 0.05` or `fraction > 0.95`. Within the guarded
range:

- `diff > 5`  → `.ahead(diff)`  — burning faster than linear
- `diff < -5` → `.headroom(-diff)`
- else        → `.onTrack`

The guard makes the ±5pp thresholds meaningful and testable; without it, a small
burst right after reset (`expected ≈ 0`) would always read `.ahead`.

### KeychainReader

- Reads generic password, service `Claude Code-credentials`, parses JSON, returns
  `.claudeAiOauth.accessToken`.
- Errors: not found → `.notLoggedIn`.

### Store

- Holds latest good `UsageSnapshot` (cache survives transient errors).
- Refresh on: app launch, dropdown open, and a configurable timer (default 90 s).
- On dropdown open: render the cached snapshot immediately (non-blocking), kick off
  a refresh, update in place when it returns. `fetchedAt` drives a "updated Xm ago"
  / stale indicator in the dropdown footer.
- A separate timer (ticks every 30 s) recomputes the "Resets in …" countdown labels
  from the cached `resets_at` — clock advances without re-fetching. It runs only
  while the label/dropdown is visible; suspended otherwise, so idle CPU stays near
  zero.

## UI

### Menu bar label (always visible)

- Default: `◔ 67%` where `% remaining = 100 - five_hour.utilization`.
- **Convention:** the menu-bar label shows *remaining* (glance value: "how much
  is left"); dropdown progress bars show *utilization/consumed*. This inversion is
  deliberate and the only place "remaining" is used — bars and Settings labels all
  use consumed %.
- Color (by % remaining): `>= 50` green, `20–<50` yellow, `< 20` red.
- Customizable in Settings: `% remaining` / `time to reset` / `icon only` / combined.

### Dropdown (`.menuBarExtraStyle(.window)`)

```
┌──────────────────────────────┐
│ Session 5h         ████░░ 67% │
│ Resets in 2h14 · 18:40        │
│                               │
│ Weekly (7d)        ██████░ 81%│
│ Resets in 3d 4h               │
│ Pace: ON TRACK                │
│                               │
│ Extra usage        $12.40     │   ← only if is_enabled
│  of $50.00                    │
│ ──────────────────────────    │
│ ⚙ Settings    ↻ Refresh       │
└──────────────────────────────┘
```

- Progress bars per section.
- Extra-usage section hidden when `is_enabled == false`. When enabled with a
  limit, the bar fills by `utilization`. When enabled but `monthly_limit` is
  null/0, show only the used amount (no "of $X" line, no bar).
- Rendered as a list of provider sections (forward-compat with OpenAI/etc.).

### Settings (`Settings` scene)

- Menu bar content (segmented choice).
- Launch at login (`SMAppService`).
- Token status (logged in / expired) + hint.
- Refresh interval.

## Error handling (graceful, never crash)

| Condition | Behavior |
|-----------|----------|
| No Keychain credential | "Log in to Claude Code" state |
| Local `expiresAt` in the past | Skip the API call, show "Token expired" + hint to run `claude login` |
| HTTP 401 (or response `error` "expired"/"unauthorized") | "Token expired" state + hint to run `claude login`; keep last good snapshot. No automatic token refresh in v1. |
| Network error | Error badge on section; keep last good snapshot |
| Unexpected response shape | Log, show stale data, do not crash |

The app is `LSUIElement` (no Dock icon), opens no window until clicked. Target:
~zero idle CPU, low RAM.

## Testing (TDD)

- **Provider mapping:** `URLProtocol` mock for `/api/oauth/usage` responses; assert
  JSON → `UsageSnapshot` mapping. Fixtures: normal, `extra_usage` disabled,
  `extra_usage` enabled with null `monthly_limit`, missing `seven_day`, null
  `resets_at`, token-expired error, malformed/unknown fields.
- **Pace:** deterministic tests with an injected clock — ahead / on-track / headroom
  boundaries (±5pp) **and** the guard boundaries (`fraction` < 0.05 and > 0.95 → nil).
- **KeychainReader:** parsing of the credentials JSON (valid, missing token field,
  expired `expiresAt`, missing `expiresAt`).
- **UI:** smoke test of `utilization → color` and `% remaining` computation.

## Out of scope (v1)

- OpenAI / other providers (architecture ready, not implemented).
- Admin API cost/token reports and per-model breakdown.
- Local `~/.claude` log parsing.
- App Store / notarized distribution.
- Fixed weekly anchor (rolling 7d only).
