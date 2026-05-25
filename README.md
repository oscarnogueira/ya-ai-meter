# ya-ai-meter

A lightweight macOS menu bar app that shows your Claude subscription usage at a glance.

## What it shows

- **Session usage** — percentage of the 5-hour rolling session limit consumed
- **Weekly usage** — percentage of the 7-day rolling window limit consumed
- **Extra usage cost** — any overage charges accrued beyond the base plan
- **Pace** — whether your current consumption rate is on track for the billing period

Data is fetched from the Anthropic OAuth usage endpoint (see note below).

## Requirement

You must be logged into Claude Code before running the app:

```bash
claude login
```

The app reads your OAuth token from the `Claude Code-credentials` Keychain item that `claude login` creates. No token means no data.

## Running

### Development

```bash
swift run YaAIMeter
```

The app will appear in the menu bar immediately. The "Launch at login" setting in the menu **does not work** with `swift run` — it requires the packaged `.app` bundle (see below).

### Release build (packaged `.app`)

```bash
bash scripts/package_app.sh
```

This runs `swift build -c release`, then assembles `YaAIMeter.app` in the project root. Move it to `/Applications` if you want it available system-wide.

> **Launch at login** uses `SMAppService.mainApp` and only functions when the app is run as a properly packaged `.app` bundle, not via `swift run`.

## Tests

```bash
swift test
```

27 tests covering the `YaAIMeterCore` library (response parsing, error handling, session/weekly metrics computation).

## Note on the usage endpoint

The app uses Anthropic's OAuth usage API with the `anthropic-beta: oauth-2025-04-20` header. This is an unofficial/beta endpoint and its response format may change without notice. If the app stops displaying data, check whether the endpoint or token format has changed.

## Extending

The `UsageProvider` protocol in `YaAIMeterCore` is the designed extension point. To add support for another AI service (OpenAI, Gemini, etc.), implement `UsageProvider` and wire it into the menu — no refactoring of the existing Claude integration required.
