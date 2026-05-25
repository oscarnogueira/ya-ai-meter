# ya-ai-meter — Design

**Date:** 2026-05-24
**Status:** Approved

## Summary

A lightweight macOS menu bar app that shows how much of the current AI-service
usage quota has been consumed and how long until it renews. v1 targets Claude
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
change. It is what Claude Code uses, so it is stable in practice. It reads only
the user's own usage with the user's own token (no ToS concern for personal use).
The app must degrade gracefully if the response shape changes.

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
    let fiveHour: Window
    let sevenDay: Window
    let extraUsage: ExtraUsage?   // nil when is_enabled == false
    let pace: Pace                // derived
    let fetchedAt: Date
}

struct ExtraUsage { let usedDollars: Double; let limitDollars: Double; let utilization: Double }

enum Pace { case ahead(Double), onTrack, headroom(Double) }   // diff in percentage points
```

### Pace calculation

For the 7-day window:

```
elapsed   = now - (sevenDay.resetsAt - 7 days)
expected  = elapsed / 604800 * 100         // linear %
diff      = sevenDay.utilization - expected
```

- `diff > 5`  → `.ahead(diff)`  — burning faster than linear
- `diff < -5` → `.headroom(-diff)`
- else        → `.onTrack`

### KeychainReader

- Reads generic password, service `Claude Code-credentials`, parses JSON, returns
  `.claudeAiOauth.accessToken`.
- Errors: not found → `.notLoggedIn`.

### Store

- Holds latest good `UsageSnapshot` (cache survives transient errors).
- Refresh on: app launch, dropdown open, and a configurable timer (default 60–120 s).
- A separate lightweight timer recomputes "time until reset" (clock advances even
  without new data).

## UI

### Menu bar label (always visible)

- Default: `◔ 67%` where `% remaining = 100 - five_hour.utilization`.
- Color: green > 50%, yellow 20–50%, red < 20%.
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
- Extra-usage section hidden when `is_enabled == false`.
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
| 401 / `error` "expired"/"unauthorized" | "Token expired" state + hint to run `claude login`; keep last good snapshot |
| Network error | Error badge on section; keep last good snapshot |
| Unexpected response shape | Log, show stale data, do not crash |

The app is `LSUIElement` (no Dock icon), opens no window until clicked. Target:
~zero idle CPU, low RAM.

## Testing (TDD)

- **Provider mapping:** `URLProtocol` mock for `/api/oauth/usage` responses; assert
  JSON → `UsageSnapshot` mapping. Fixtures: normal, `extra_usage` disabled,
  token-expired error, malformed/unknown fields.
- **Pace:** deterministic tests with an injected clock — ahead / on-track / headroom
  boundaries.
- **KeychainReader:** parsing of the credentials JSON (valid, missing field).
- **UI:** smoke test of `utilization → color` and `% remaining` computation.

## Out of scope (v1)

- OpenAI / other providers (architecture ready, not implemented).
- Admin API cost/token reports and per-model breakdown.
- Local `~/.claude` log parsing.
- App Store / notarized distribution.
- Fixed weekly anchor (rolling 7d only).
