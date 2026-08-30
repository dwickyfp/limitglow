# LimitGlow — Design Specification

- **Date:** 2026-08-30
- **Status:** Approved (pending user review of this document)
- **Author:** Dwicky Feriansyah Putra
- **License (planned):** MIT

## 1. Summary

LimitGlow is a standalone, open-source, native macOS 26+ app that turns the
MacBook notch into a glanceable surface for:

1. **AI subscription quota** — Claude (session + weekly) and Codex/ChatGPT
   (session + weekly), shown as progress rings in the collapsed notch.
2. **Hermes agent activity** — live status (thinking, tool running, waiting
   approval, completed, error) shown as a glow/pulse and detail rows in the
   expanded panel.

The app is built for macOS 26 (Tahoe) and uses the system Liquid Glass
material natively. It does not require any cloud account of its own.

Tagline: **"AI limits and activity, at a glance."**

## 2. Goals and Non-Goals

### Goals

- G1. Show Claude 5-hour/session and 7-day/weekly usage percentages with reset
  times.
- G2. Show Codex (ChatGPT plan) primary (5h) and secondary (weekly) usage
  percentages with reset times.
- G3. Show live Hermes activity state pushed over a local event bridge, with
  user-selectable privacy detail level.
- G4. Native look: Liquid Glass surfaces, correct notch geometry, multi-display
  support, virtual notch on notchless Macs/external displays.
- G5. Zero-credential-friction onboarding: reuse existing local logins
  (Claude Code, Codex CLI) in read-only fashion.
- G6. Privacy-first: no telemetry, no prompt/response content persisted, no
  tokens logged or stored beyond OS-managed session access.
- G7. Distributable as MIT open source via GitHub Releases and Homebrew.

### Non-Goals (MVP)

- N1. Usage history charts, export, or analytics.
- N2. Cloud sync or a LimitGlow account.
- N3. Public plugin system for third-party providers.
- N4. Media controls, calendar, clipboard, file shelf, or any general notch
  utility features (that is other apps' territory).
- N5. Windows/Linux versions.
- N6. Managing or renewing credentials (users log in via official CLIs).

## 3. Locked Decisions

| Decision | Choice |
| --- | --- |
| Product name | LimitGlow (cleared: no product/GitHub/trademark software conflicts found as of 2026-08-30) |
| Form | Standalone app (not a plugin for Boring Notch/OpenNook) |
| Minimum OS | macOS 26 Tahoe+ (Liquid Glass native) |
| UI stack | SwiftUI + AppKit (`NSPanel`) |
| Auth model | Read-only reuse of existing local Claude Code / Codex sessions |
| Hermes detail | 4 user-selectable privacy modes (see §8) |
| Distribution | MIT, GitHub Releases + Homebrew cask |
| Repo location | `~/Public/Project/limitglow` (GitHub: `dwickyfp/limitglow` planned) |
| Bundle ID | `app.limitglow` |
| Homebrew cask | `limitglow` |

## 4. Architecture

Three layers, strict dependency direction (UI → State → Data):

```
┌────────────────────────────────────────────────┐
│ Notch UI (SwiftUI, Liquid Glass materials)     │
│   CompactView · ExpandedView · SettingsView    │
│   NotchWindowController (AppKit NSPanel)       │
├────────────────────────────────────────────────┤
│ State Layer (@Observable, actor-isolated)      │
│   UsageStore · ActivityStore · SettingsStore   │
├────────────────────────────────────────────────┤
│ Data Layer                                     │
│   ClaudeProvider   (statusline ingest primary, │
│                     oauth usage fallback)      │
│   CodexProvider    (wham/usage polling)        │
│   HermesBridge     (Unix socket / SSE server)  │
│   CredentialReader (read-only session locator) │
└────────────────────────────────────────────────┘
```

Rules:

- Providers never import SwiftUI. State stores expose plain value types
  (`UsageSnapshot`, `ActivityEvent`) that UI renders.
- All networking and file reads run on background actors; UI only observes.
- One `Provider` protocol: `var snapshot: UsageSnapshot?`, `func refresh()`,
  `var status: ProviderStatus` (`.live`, `.stale`, `.unavailable`, `.error`).

## 5. Components

### 5.1 NotchWindowController (AppKit)

- `NSPanel` with `.borderless`, `.nonactivatingPanel`.
- Window level `.statusBar`; collection behavior `.canJoinAllSpaces`,
  `.stationary`, `.fullScreenAuxiliary`.
- Geometry per screen from `NSScreen.safeAreaInsets`,
  `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`, `CGDisplayIsBuiltin`.
- Collapsed state: click-through outside hit zone; expanded on hover or click
  (setting). Re-anchors on `didChangeScreenParametersNotification`.
- Notchless displays render a virtual centered pill.

### 5.2 CompactView

- Left ring: Claude session %; right ring: Codex primary %.
- Ring color: normal → amber at >80% → red at >95%; stale state shows dashed
  ring at last value with a small "stale" glyph.
- Hermes indicator: small glow dot under/next to the notch edge; animated
  pulse while `thinking`/`tool_running`, amber for `waiting_approval`, green
  check flash 2–3 s on `completed`, red on `error`.

### 5.3 ExpandedView

- Per-provider cards: session/weekly %, reset countdown, provider status.
- Hermes section: current state, model label (e.g. `wr/gpt-5.6-sol`), current
  tool + elapsed, last error if any. Content depth obeys the active privacy
  mode (§8).
- Quick actions: open provider settings, mute Hermes glow, refresh now.

### 5.4 SettingsView

- Enable/disable each provider; polling intervals (defaults: Claude fallback
  3–5 min, Codex 60–180 s).
- Hermes privacy mode selector (§8) with explicit privacy warning when Full
  is chosen.
- Launch at login (`SMAppService`), display selection, hover-vs-click expand.

### 5.5 ClaudeProvider

- **Primary: statusline ingest.** LimitGlow ships a tiny helper binary that
  Claude Code's statusline hook invokes (or pipes to), emitting the documented
  statusline JSON (including `rate_limits.five_hour.used_percentage`,
  `rate_limits.seven_day.*`, `resets_at`). The helper POSTs/writes the
  snapshot to the bridge socket; the app updates instantly after each Claude
  Code turn. No OAuth token access needed in this path.
- **Fallback: oauth usage endpoint** `GET https://api.anthropic.com/api/oauth/usage`
  using the existing Claude Code OAuth session, read-only. Undocumented
  endpoint — treat as best-effort; strict 429 handling with exponential
  backoff; never poll faster than 3 min.
- Snapshot cache: last good values always retained and marked `.stale` after
  2× interval without update.

### 5.6 CodexProvider

- `GET https://chatgpt.com/backend-api/wham/usage` with auth material from the
  local Codex CLI session (read-only). Response maps to:
  `primary_window` (5h) → session ring; `secondary_window` (weekly) → weekly
  row; `used_percent`, `reset_at` per window.
- Poll 60–180 s (setting), jittered. On 401/403 → `.unavailable` with "sign in
  via Codex CLI" hint. On 429 → backoff, keep stale cache.

### 5.7 HermesBridge

- Transport: **Unix domain socket** at `~/Library/Application
  Support/LimitGlow/hermes.sock` (primary), plus an optional localhost
  **SSE** endpoint (default `127.0.0.1:<port>/events`) for simpler producers.
  Socket and port are only reachable by the current user.
- Hermes side ships a small Python emit helper (`limitglow-emit`) and optional
  Hermes plugin/hooks that publish state transitions (see §7 event contract).
- The bridge is an event **receiver only** — it never reads chat content from
  Hermes configuration or logs; detail fields are whatever the emitter sends.

### 5.8 CredentialReader

- Locates Claude Code and Codex CLI local session material read-only.
- Never writes, moves, or deletes credentials; never stores copies in app
  containers; never logs token values.
- If material is absent/expired → provider `.unavailable`, UI instructs the
  user to run the official CLI login. The app performs no login flows itself.

## 6. Data Contracts

### 6.1 UsageSnapshot (internal value type)

```swift
struct UsageSnapshot {
  let provider: ProviderID            // .claude | .codex
  let windows: [WindowUsage]          // session/5h + weekly
  let fetchedAt: Date
  let status: ProviderStatus
}
struct WindowUsage {
  let kind: WindowKind                // .session | .weekly
  let usedPercent: Double
  let resetsAt: Date?
}
```

### 6.2 Claude statusline ingest (primary path input)

```json
{
  "rate_limits": {
    "five_hour": { "used_percentage": 42.5, "resets_at": 1743872400 },
    "seven_day": { "used_percentage": 28.3, "resets_at": 1744300800 }
  }
}
```

Parser is tolerant: missing `resets_at` → nil; unknown fields ignored; both
windows optional.

### 6.3 Codex wham/usage (expected shape, tolerant parser)

```json
{
  "primary_window":   { "used_percent": 21.0, "reset_at": 1756513200 },
  "secondary_window": { "used_percent": 52.4, "reset_at": 1756900000 }
}
```

### 6.4 Hermes event contract (bridge)

```json
{
  "v": 1,
  "source": "hermes",
  "session_id": "20260621_141857_d7dba084",
  "state": "tool_running",
  "model": "wr/gpt-5.6-sol",
  "tool": "web_search",
  "task_summary": "Researching notch architecture",
  "detail": {},
  "started_at": "2026-08-30T09:00:00+07:00"
}
```

- `state` ∈ `idle | receiving | thinking | tool_running | responding |
  completed | waiting_approval | rate_limited | offline | error | cancelled`
- `task_summary` present only in contextual/full modes; `detail` (prompt
  excerpts, tool args) only in full mode. Producers decide what they send;
  the app only renders what arrives, gated by the user's selected mode.

## 7. Hermes Privacy Modes

| Mode | Renders |
| --- | --- |
| `minimal` (default) | State word + glow/pulse only |
| `standard` | + model, tool name, elapsed timer |
| `contextual` | + `task_summary` one-liner |
| `full` | + `detail` fields (prompt excerpt, tool arguments, response snippet) — shows a privacy warning dialog before first enable |

The mode filters rendering, not just collection: even if a producer sends
`detail`, non-full modes never display or persist it.

## 8. Activity State Machine

```
idle → receiving → thinking ⇄ tool_running → responding → completed → (idle)
                         │
                         ├→ waiting_approval → (user acts) → thinking
                         ├→ rate_limited → thinking/idle
                         └→ error / cancelled → idle
offline: bridge socket closed or emitter heartbeat missed (>90 s)
```

Timers: elapsed shown per active state; `completed` checkmark auto-clears in
3 s.

## 9. Error Handling & Degradation

| Failure | Behavior |
| --- | --- |
| Endpoint 429 | Exponential backoff + jitter; mark `.stale`; never hammer |
| Endpoint 401/403 | `.unavailable` + "log in via official CLI" hint |
| Network down | `.stale` with last values; auto-resume |
| Bridge socket dead | Hermes dot grey; quota features unaffected |
| Malformed payload | Drop event, increment parse-error counter, keep last good |
| Clock skew on resets | Clamp negative countdowns to 0 |

## 10. Security & Privacy

- No telemetry, no crash reporting service, no analytics.
- Outbound network limited to: Anthropic usage endpoint, ChatGPT wham/usage
  endpoint. All other rendering is local.
- Secrets: read-only session use; never written to UserDefaults, files, or
  logs; redacted in any diagnostics output.
- Socket/SSE bound to user-local access only.
- Sandboxing: app runs non-sandboxed (needs cross-container reads of CLI
  session material); this is disclosed in the README with rationale.

## 11. Testing Strategy

- **Unit:** JSON parsers (statusline, wham, Hermes events — including
  malformed inputs), state machine transitions, percent→color thresholds,
  countdown clamping.
- **Integration:** HermesBridge with a scripted fake producer (socket + SSE);
  provider refresh with mocked URLProtocol responses (200/429/401/malformed).
- **Manual checklist:** multi-display attach/detach, notchless external
  display, Dark/Light, Stage Manager, full-screen spaces, login items via
  SMAppService, hover vs click expand.

## 12. Distribution

- MIT `LICENSE` at repo root.
- GitHub Releases: notarized `.dmg` (Developer ID when available; until then
  unsigned builds with documented Gatekeeper right-click open step).
- Homebrew cask `limitglow` (own tap: `dwickyfp/tap`).
- README includes: screenshots, privacy modes table, Claude statusline setup
  snippet, Hermes plugin pointer, build-from-source instructions (Xcode 26).

## 13. Milestones (high level; detailed plan separate)

- **M0 — Shell:** repo scaffold, NSPanel notch window, correct geometry on
  builtin + external, virtual notch, Liquid Glass surface, settings skeleton.
- **M1 — Usage v1:** ClaudeProvider (statusline ingest + oauth fallback),
  CodexProvider, rings + expanded cards, stale/error states.
- **M2 — Hermes:** bridge socket + SSE, emit helper, state machine UI, privacy
  modes, warning dialog for Full.
- **M3 — Polish:** launch at login, multi-display edge cases, animations,
  i18n strings, icon.
- **M4 — Release:** MIT + README + screenshots, DMG packaging, cask, v0.1.0
  tag.

## 14. Risks & Open Items

- **Undocumented endpoints:** `oauth/usage` and `wham/usage` may change or
  rate-limit; mitigated by statusline-primary design for Claude and tolerant
  parsers + stale states everywhere.
- **Statusline adoption:** users must enable the statusline hook for
  live Claude data; fallback endpoint keeps value without it.
- **Notch geometry variance** across panel sizes/external displays: covered in
  M0 manual matrix.
- **Trademark:** informal web clearance only (clean as of 2026-08-30); formal
  USPTO search deferred until commercialization.
- **Open item:** exact auth-material location/refresh for Codex CLI sessions
  to be pinned down in implementation plan with a local inspection spike.

## 15. References

- Boring Notch (GPL-3.0, UI reference only, no code reuse):
  https://github.com/TheBoredTeam/boring.notch
- DynamicNotch (GPL-3.0, reference only): https://github.com/jackson-storm/DynamicNotch
- OpenNook (MIT): https://github.com/glendonC/opennook
- CodexBar (MIT, provider-integration reference): https://github.com/steipete/CodexBar
- Apple: Liquid Glass — https://developer.apple.com/design/human-interface-guidelines/materials
- Apple: `NSPanel`/`NSScreen.safeAreaInsets` — https://developer.apple.com/documentation/appkit/nsscreen
