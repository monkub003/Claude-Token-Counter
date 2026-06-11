# Claude Token Counter

> **🍎 For Apple Silicon Macs only** — requires an M-series Mac running macOS 26 (Tahoe) or later. Intel Macs are not supported.

A lightweight macOS **menu-bar app** that shows your live Claude usage and alerts
you before you hit a limit. Built with SwiftUI and macOS 26's **Liquid Glass**
design language, it sits in the top-right status bar, idles at ~0% CPU, and
mirrors the exact percentages shown in Claude's own settings.

<p align="center">
  <img src="docs/icon.png" width="120" alt="App icon">
</p>

## Features

- **Top-right menu bar** — no Dock icon (`LSUIElement`); shows a gauge glyph plus
  the live percentage of your most-utilized limit, tinted green → yellow → orange → red.
- **Exact numbers** — reads the same live data Claude's settings show
  (session 5h, weekly all-models, weekly Opus/Sonnet) — not a local approximation.
- **Liquid Glass popover** — a progress ring for the binding limit, plus a bar and
  reset countdown for every active window.
- **80% alert** — fires a system notification once when any window crosses your
  threshold (default 80%, selectable 50/70/80/90), and re-arms when it drops back.
- **Gentle & resilient** — polls every 5 min by default (2/5/10/15m), backs off
  exponentially on rate limits, and keeps showing the last good reading on a
  transient error instead of blanking.

## How it works

Claude Code does **not** persist usage percentages to disk — they're fetched live.
This app does the same thing:

1. Reads the OAuth token from the login Keychain
   (service `Claude Code-credentials`, field `claudeAiOauth.accessToken`) via the
   Apple-signed `security` tool.
2. Calls `GET https://api.anthropic.com/api/oauth/usage` with that bearer token.
3. Parses the `five_hour` / `seven_day` / `seven_day_opus` / `seven_day_sonnet`
   windows (`utilization` percent + `resets_at`) and renders them.

The token is refreshed by Claude Code itself; on a `401` the app simply re-reads
the Keychain. Nothing is written anywhere except the app's own preferences
(refresh interval and alert threshold in `UserDefaults`).

## Requirements

| Requirement | Notes |
|---|---|
| **macOS 26 (Tahoe) or later** | Uses Liquid Glass APIs; `LSMinimumSystemVersion 26.0`. |
| **Apple Silicon (arm64)** | Release build is arm64-only. |
| **Claude Code installed & signed in** | The app reads *that device's* logged-in account. Without it: "Sign in with Claude Code first". |

## Install

1. Open `dist/ClaudeTokenCounter.dmg` and drag the app to **Applications**.
2. The app is **ad-hoc signed**, not notarized. On first launch (especially if the
   DMG was copied from another Mac), right-click the app → **Open** to clear
   Gatekeeper, or run:
   ```sh
   xattr -dr com.apple.quarantine "/Applications/Claude Token Counter.app"
   ```
3. On first run, allow the one-time **Keychain** prompt (Always Allow) and the
   **Notifications** permission.

## Build from source

Requires the Swift toolchain (Command Line Tools are enough — no full Xcode needed).

```sh
# Compile, assemble the .app, ad-hoc sign, and package the DMG:
./scripts/build_dmg.sh

# Regenerate the app icon (optional):
./scripts/make_icns.sh

# Quick end-to-end check of the live data path (prints to stdout, no UI):
swift run ClaudeTokenCounter --dump
```

Output lands in `dist/` (`Claude Token Counter.app` and `ClaudeTokenCounter.dmg`).

## Project layout

```
Package.swift                     SwiftPM manifest (macOS 26, executable target)
Sources/ClaudeTokenCounter/
  App.swift                       @main app, MenuBarExtra, menu-bar label, --dump mode
  ContentView.swift               Liquid Glass popover (ring, per-window bars, controls)
  UsageMonitor.swift              Polling timer, backoff, notifications, settings
  RateLimitClient.swift           Keychain token read + usage API call + JSON parsing
scripts/
  build_dmg.sh                    Build → .app → sign → .dmg
  make_icns.sh                    Render icon → AppIcon.icns
  render_icon.swift               CoreGraphics icon artwork (gauge ring on glass squircle)
  Info.plist                      Bundle metadata (LSUIElement, min OS, icon)
```

## Privacy

Everything runs locally. The only network call is to Anthropic's usage endpoint,
authenticated with your existing Claude Code session. No API keys, tokens, or
usage data are stored, logged, or sent anywhere else.

## Notes & limitations

- Reflects the account currently signed into Claude Code on the host device.
  Rate limits are account-level, so the numbers match across devices on the same account.
- Intel Macs and macOS older than 26 are not supported by the current build
  (a universal binary or a `.ultraThinMaterial` fallback for older systems is possible).
- If you see a "Rate-limited · retry in Nm" banner, the usage endpoint is briefly
  cooling down; the app keeps your last reading and recovers automatically.
