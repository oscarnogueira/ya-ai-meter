# ya-ai-meter

**Yet Another AI Meter** — a lightweight macOS menu bar app that shows your Claude
subscription usage at a glance, with how much is left and how long until it resets.

Built natively in Swift/SwiftUI with no external dependencies, so it stays small and
has a tiny footprint.

<p align="center">
  <img src="assets/dropdown.png" alt="ya-ai-meter dropdown" width="420">
</p>

> ⚠️ Usage data comes from an **unofficial/beta** Anthropic endpoint. See
> [Note on the usage endpoint](#note-on-the-usage-endpoint).

---

## Features

- **Menu bar item** with a small filling bar and a number, colored by how much of
  your **5-hour session** is left:
  - 🟢 green ≥ 50% remaining · 🟡 yellow 20–50% · 🔴 red < 20%
- **Customizable label** — choose what the menu bar shows:
  `% remaining`, `% consumed`, `time to reset`, either `%` combined with the reset
  time, or icon-only. The reset time stays neutral; only the `%` and bar are colored.
- **Dropdown** with full detail:
  - **Session (5h)** and **Weekly (7d)** windows, each with a usage bar.
  - A **pace marker** on each bar — a tick showing where an even (linear) pace would
    put you right now — plus a colored status: **Headroom**, **On track**, or **Ahead**.
  - **Extra usage** cost (pay-as-you-go) when enabled on your account.
- **Pacing settings** — a dedicated tab explaining the concept and letting you tune the
  "on-track" band (±1–20 percentage points, default ±5).
- **Auto-refresh** on a configurable interval (default 90s), running whether or not the
  dropdown is open.
- **Hover tooltip** summarizing session, weekly, pace, and extra usage.
- **Launch at login** (when run as a packaged `.app`).
- Lives only in the menu bar — no Dock icon.

---

## Requirements

- macOS 13 (Ventura) or later.
- **You must be logged into Claude Code:**

  ```bash
  claude login
  ```

  The app reads your OAuth token from the `Claude Code-credentials` Keychain item that
  `claude login` creates. No login → the app shows "Log in to Claude Code".

---

## Install / Run

### Download (DMG)

Grab the latest `YaAIMeter.dmg` from the [Releases](https://github.com/oscarnogueira/ya-ai-meter/releases)
page, open it, and drag `YaAIMeter.app` to `/Applications`.

The app is ad-hoc signed but **not notarized** by Apple, so macOS quarantines it on
first launch. On macOS 15 (Sequoia) the right-click → Open shortcut no longer works;
clear the quarantine flag once from the Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/YaAIMeter.app
```

Then open it normally. (Alternatively, build from source below — local builds aren't
quarantined.)

### Build from source

```bash
bash scripts/package_app.sh
```

This runs `swift build -c release` and assembles `YaAIMeter.app` in the project root.
Move it to `/Applications` if you want it system-wide, then open it:

```bash
open YaAIMeter.app
```

> **Launch at login** uses `SMAppService` and only works from the packaged `.app`,
> not from `swift run`.

### Development

```bash
swift run YaAIMeter
```

The item appears in the menu bar immediately. Use this for quick iteration; note the
"Launch at login" toggle won't take effect under `swift run`.

To quit: click the menu bar item and press the **power** button (or
`osascript -e 'quit app "YaAIMeter"'`).

---

## Tests

```bash
swift test
```

The `YaAIMeterCore` library is fully unit-tested (response decoding/mapping, credential
parsing, pace computation and the on-track band, formatting, the provider's auth/error
paths, and the store's cache/error behavior). UI is in the thin `YaAIMeter` executable
target.

---

## How it works

```
UI (SwiftUI)  ──►  Store (ObservableObject)  ──►  UsageProvider
MenuBarExtra        refresh loop, cache,            ClaudeOAuthUsageProvider:
+ dropdown          error state                     Keychain token → /api/oauth/usage
+ settings
```

- `YaAIMeterCore` holds all logic and is UI-free, so it runs under `swift test` with no
  app host.
- The provider reads the OAuth token from the Keychain and calls
  `GET https://api.anthropic.com/api/oauth/usage` with the
  `anthropic-beta: oauth-2025-04-20` header.
- Pace compares actual utilization against the linear-expected pace for the window
  (`computePace` / `expectedUtilization`), shared by the 5h and 7d windows.

### Note on the usage endpoint

The OAuth usage endpoint is **unofficial / beta** and its response shape may change
without notice. The app degrades gracefully — missing fields render as "unavailable"
rather than crashing — but if data stops appearing, the endpoint or token format may
have changed. The single place to update mapping is `UsageResponse.toSnapshot`.

---

## Extending to other services

The `UsageProvider` protocol in `YaAIMeterCore` is the designed extension point. To add
another AI service (OpenAI, Gemini, …), implement `UsageProvider`, declare which metrics
it exposes, and add it to the store — no changes to the existing Claude integration.

---

## License

MIT © 2026 Oscar Nogueira. See [LICENSE](LICENSE).

Made with ☕ and 🍊 in Winter Garden, FL.
