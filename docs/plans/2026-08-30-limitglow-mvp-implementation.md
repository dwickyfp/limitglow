# LimitGlow MVP Implementation Plan

> **For Hermes:** Use subagent-driven-development skill to implement this plan task-by-task.

**Goal:** Build and release LimitGlow v0.1.0: a native macOS 26+ Liquid Glass notch app showing Claude/Codex usage and live Hermes activity with four privacy modes.

**Architecture:** SwiftUI/AppKit UI observes actor-isolated state stores. Provider adapters emit tolerant, normalized `UsageSnapshot` values; a local Unix socket/SSE bridge emits normalized `ActivityEvent` values. UI never reads credentials or transport payloads directly.

**Tech Stack:** Swift 6.3, SwiftUI, AppKit (`NSPanel`), Observation, Swift Testing/XCTest, Network/Foundation, ServiceManagement, Python 3 helper for Hermes, Xcode 26+, GitHub Actions, Homebrew.

**Source design:** `docs/specs/2026-08-30-limitglow-design.md`

---

## Phase gates

Do not begin a phase until every acceptance criterion in the previous gate passes.

- **Gate M0:** Native shell launches, anchors correctly, expands/collapses, supports built-in and virtual notch.
- **Gate M1:** Claude/Codex fixtures parse; polling/cache/stale/error states render without real credentials.
- **Gate M2:** Hermes bridge receives events; state machine and all privacy modes behave correctly.
- **Gate M3:** Real local sessions are inspected read-only and both available providers refresh successfully (or verified unavailable with exact reason).
- **Gate M4:** Tests/build/notarization packaging checks pass; v0.1.0 artifacts reproducible.

## Prerequisite: activate full Xcode 26

**Current verified state (2026-08-30):** Swift 6.3.3 is installed, but `xcodebuild` reports that `/Library/Developer/CommandLineTools` is active and full Xcode is unavailable.

1. Install Xcode 26+ from Apple.
2. Run:

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -license accept
xcodebuild -version
swift --version
```

Expected: Xcode 26.x and Swift 6.3.x; no CommandLineTools error.

No implementation task may claim a successful app build before this prerequisite passes.

---

## Task 1: Scaffold the Swift package and app target

**Objective:** Create a buildable macOS 26 app and test target with no external dependencies.

**Files:**
- Create: `Package.swift`
- Create: `Sources/LimitGlowApp/LimitGlowApp.swift`
- Create: `Sources/LimitGlowCore/LimitGlowCore.swift`
- Create: `Tests/LimitGlowCoreTests/SmokeTests.swift`
- Create: `LICENSE`

**Steps:**
1. Write `SmokeTests.swift` importing `Testing` and `@testable import LimitGlowCore`; assert `LimitGlowCore.minimumOS == 26`.
2. Run `swift test`; expected FAIL because module/type does not exist.
3. Add `Package.swift` with macOS `.v26`, executable target `LimitGlowApp`, library target `LimitGlowCore`, and test target.
4. Add `public enum LimitGlowCore { public static let minimumOS = 26 }` and a minimal `@main` SwiftUI app.
5. Run `swift test`; expected PASS.
6. Run `swift build`; expected PASS.
7. Commit: `chore: scaffold LimitGlow macOS app`.

## Task 2: Define provider and activity domain models

**Objective:** Establish immutable, Sendable contracts used across data, state, and UI layers.

**Files:**
- Create: `Sources/LimitGlowCore/Domain/UsageModels.swift`
- Create: `Sources/LimitGlowCore/Domain/ActivityModels.swift`
- Test: `Tests/LimitGlowCoreTests/DomainModelTests.swift`

**Steps:**
1. Write failing tests for percent clamping (0...100), optional reset times, provider statuses, and decoding each activity state.
2. Run `swift test --filter DomainModelTests`; expected FAIL.
3. Implement `ProviderID`, `WindowKind`, `ProviderStatus`, `WindowUsage`, `UsageSnapshot`, `ActivityState`, `PrivacyMode`, and `ActivityEvent` as `Sendable`, `Equatable` value types.
4. Ensure `usedPercent` clamps NaN/negative/>100 inputs.
5. Re-run filtered tests; expected PASS.
6. Commit: `feat: add usage and activity domain models`.

## Task 3: Implement tolerant Claude statusline parser

**Objective:** Convert Claude statusline JSON into normalized usage snapshots without crashing on partial payloads.

**Files:**
- Create: `Sources/LimitGlowCore/Providers/ClaudeStatuslineParser.swift`
- Create: `Tests/LimitGlowCoreTests/Fixtures/claude-statusline.json`
- Test: `Tests/LimitGlowCoreTests/ClaudeStatuslineParserTests.swift`

**Steps:**
1. Add fixture with `five_hour`, `seven_day`, unknown fields, and epoch reset timestamps.
2. Write failing tests for full, missing-reset, one-window, malformed, and out-of-range payloads.
3. Run `swift test --filter ClaudeStatuslineParserTests`; expected FAIL.
4. Implement parser using `JSONDecoder`; ignore unknown fields; return typed parse errors without secrets/payload echo.
5. Run tests; expected PASS.
6. Commit: `feat: parse Claude statusline usage`.

## Task 4: Implement tolerant Codex usage parser

**Objective:** Normalize Codex `wham/usage` payloads into session and weekly windows.

**Files:**
- Create: `Sources/LimitGlowCore/Providers/CodexUsageParser.swift`
- Create: `Tests/LimitGlowCoreTests/Fixtures/codex-usage.json`
- Test: `Tests/LimitGlowCoreTests/CodexUsageParserTests.swift`

**Steps:**
1. Write failing tests for `primary_window`, `secondary_window`, missing reset, malformed JSON, and clamping.
2. Run filtered tests; expected FAIL.
3. Implement parser with explicit field mapping; unknown fields ignored.
4. Run tests; expected PASS.
5. Commit: `feat: parse Codex usage snapshots`.

## Task 5: Build provider refresh/cache/backoff primitives

**Objective:** Share polling, last-good cache, stale status, jitter, and exponential backoff without provider duplication.

**Files:**
- Create: `Sources/LimitGlowCore/Providers/UsageProvider.swift`
- Create: `Sources/LimitGlowCore/Providers/RefreshPolicy.swift`
- Create: `Sources/LimitGlowCore/Providers/SnapshotCache.swift`
- Test: `Tests/LimitGlowCoreTests/RefreshPolicyTests.swift`
- Test: `Tests/LimitGlowCoreTests/SnapshotCacheTests.swift`

**Steps:**
1. Write failing deterministic tests with injected clock/random source for retry delays, max delay, stale threshold, and last-good retention.
2. Run filtered tests; expected FAIL.
3. Implement `UsageProvider` protocol and actor-safe policy/cache types.
4. Never use `Task.sleep` directly in tests; inject `Clock`.
5. Run tests; expected PASS.
6. Commit: `feat: add provider refresh and cache policies`.

## Task 6: Implement mocked Claude and Codex HTTP clients

**Objective:** Exercise 200/401/403/429/network/malformed behavior without real sessions.

**Files:**
- Create: `Sources/LimitGlowCore/Networking/HTTPClient.swift`
- Create: `Sources/LimitGlowCore/Providers/ClaudeUsageProvider.swift`
- Create: `Sources/LimitGlowCore/Providers/CodexUsageProvider.swift`
- Create: `Tests/LimitGlowCoreTests/Support/MockHTTPClient.swift`
- Test: `Tests/LimitGlowCoreTests/UsageProviderTests.swift`

**Steps:**
1. Write failing tests asserting: 200→live snapshot; 401/403→unavailable; 429/network→stale last-good; malformed→error without payload logging.
2. Run filtered tests; expected FAIL.
3. Implement an injectable HTTP client; providers receive authorization material as an ephemeral request value and never persist it.
4. Claude fallback URL: `https://api.anthropic.com/api/oauth/usage`; Codex URL: `https://chatgpt.com/backend-api/wham/usage`.
5. Run tests; expected PASS.
6. Commit: `feat: add resilient usage providers`.

## Task 7: Implement the usage store

**Objective:** Publish provider snapshots/statuses to SwiftUI on the main actor.

**Files:**
- Create: `Sources/LimitGlowCore/State/UsageStore.swift`
- Test: `Tests/LimitGlowCoreTests/UsageStoreTests.swift`

**Steps:**
1. Write failing tests for independent provider refresh, one provider failing without affecting another, manual refresh, and cancellation.
2. Run filtered tests; expected FAIL.
3. Implement `@MainActor @Observable final class UsageStore` with injected providers.
4. Run tests; expected PASS.
5. Commit: `feat: add observable usage store`.

## Task 8: Create notch geometry engine

**Objective:** Compute panel frames for hardware-notch and virtual-notch displays independently of AppKit globals.

**Files:**
- Create: `Sources/LimitGlowCore/UI/NotchGeometry.swift`
- Test: `Tests/LimitGlowCoreTests/NotchGeometryTests.swift`

**Steps:**
1. Write failing tests using plain geometry inputs: built-in notch, notchless external, screen origin offsets, different scale factors, collapsed/expanded frames.
2. Run filtered tests; expected FAIL.
3. Implement pure `NotchGeometry.compute(input:)` returning panel/hit-zone frames.
4. Run tests; expected PASS.
5. Commit: `feat: calculate notch panel geometry`.

## Task 9: Build NSPanel shell and Liquid Glass surface

**Objective:** Launch a non-activating notch window that anchors and expands correctly.

**Files:**
- Create: `Sources/LimitGlowApp/Window/NotchPanel.swift`
- Create: `Sources/LimitGlowApp/Window/NotchWindowController.swift`
- Create: `Sources/LimitGlowApp/Views/CompactView.swift`
- Create: `Sources/LimitGlowApp/Views/ExpandedView.swift`
- Modify: `Sources/LimitGlowApp/LimitGlowApp.swift`

**Steps:**
1. Add controller-level tests where practical for style mask/collection behavior through an adapter; expected FAIL initially.
2. Implement borderless `.nonactivatingPanel`, `.statusBar`, `.canJoinAllSpaces`, `.stationary`, `.fullScreenAuxiliary`.
3. Use macOS 26 Liquid Glass APIs for expanded surfaces; keep collapsed pill opaque black.
4. Listen for display parameter changes and recompute geometry.
5. Run `swift test` and `swift build`; expected PASS.
6. Launch app and capture built-in + external/virtual-notch screenshots under `artifacts/manual/m0/`.
7. Verify panel does not activate Dock/app focus and click-through works outside its hit region.
8. Commit: `feat: add native notch panel shell`.

**Gate M0:** `swift test` and `swift build` pass; manual screenshots prove collapsed/expanded geometry and virtual notch.

## Task 10: Render provider rings and expanded cards

**Objective:** Display real store state with thresholds, reset countdowns, stale/unavailable indicators.

**Files:**
- Create: `Sources/LimitGlowApp/Views/UsageRing.swift`
- Create: `Sources/LimitGlowApp/Views/ProviderCard.swift`
- Create: `Sources/LimitGlowCore/UI/UsagePresentation.swift`
- Modify: `CompactView.swift`, `ExpandedView.swift`
- Test: `Tests/LimitGlowCoreTests/UsagePresentationTests.swift`

**Steps:**
1. Write failing tests for normal/amber/red threshold, stale styling, reset countdown clamp, unavailable text.
2. Implement pure presentation mapping, then SwiftUI views.
3. Run tests/build; expected PASS.
4. Verify fixtures render both cards and stale/unavailable states using preview/debug injection; capture screenshots.
5. Commit: `feat: render AI usage rings and cards`.

**Gate M1:** all provider/parser/presentation tests pass; fixture screenshots show live/stale/unavailable states.

## Task 11: Define Hermes event codec and state machine

**Objective:** Parse versioned events and enforce valid activity transitions/timers.

**Files:**
- Create: `Sources/LimitGlowCore/Hermes/HermesEventCodec.swift`
- Create: `Sources/LimitGlowCore/Hermes/ActivityStateMachine.swift`
- Test: `Tests/LimitGlowCoreTests/HermesEventCodecTests.swift`
- Test: `Tests/LimitGlowCoreTests/ActivityStateMachineTests.swift`

**Steps:**
1. Write failing tests for every state, unknown version/state, malformed detail, idle→thinking→tool→responding→completed, approval/error/cancel branches, 90 s offline timeout.
2. Implement tolerant codec and deterministic state machine with injected clock.
3. Run tests; expected PASS.
4. Commit: `feat: add Hermes activity event state machine`.

## Task 12: Implement user-local Unix socket bridge

**Objective:** Receive newline-delimited Hermes events locally with current-user-only permissions.

**Files:**
- Create: `Sources/LimitGlowCore/Hermes/UnixSocketBridge.swift`
- Create: `Tests/LimitGlowCoreTests/UnixSocketBridgeTests.swift`

**Steps:**
1. Write failing integration test with temporary socket path; send two events and assert order; assert socket permission `0600`; assert clean reconnect/removal.
2. Implement bridge actor; default runtime path resolved from Application Support, not hardcoded in tests.
3. Run filtered tests; expected PASS.
4. Commit: `feat: receive Hermes events over Unix socket`.

## Task 13: Add optional localhost SSE receiver

**Objective:** Support simple HTTP event producers without exposing a network interface.

**Files:**
- Create: `Sources/LimitGlowCore/Hermes/LocalSSERelay.swift`
- Test: `Tests/LimitGlowCoreTests/LocalSSERelayTests.swift`

**Steps:**
1. Write failing tests asserting loopback-only binding, event framing, invalid event rejection, and shutdown.
2. Implement minimal Foundation/Network relay; no remote binding; port configurable/ephemeral in tests.
3. Run tests; expected PASS.
4. Commit: `feat: add loopback Hermes event relay`.

## Task 14: Build Hermes emit helper and plugin adapter

**Objective:** Give Hermes a stable producer command without leaking full payloads by default.

**Files:**
- Create: `Tools/hermes/limitglow_emit.py`
- Create: `Tools/hermes/test_limitglow_emit.py`
- Create: `Tools/hermes/README.md`
- Create: `Integrations/Hermes/README.md`

**Steps:**
1. Write failing Python `unittest` cases for minimal/standard/contextual/full payload filtering, Unix socket send, and secret-key redaction (`authorization`, `api_key`, `token`, `password`).
2. Run `python3 -m unittest Tools/hermes/test_limitglow_emit.py -v`; expected FAIL.
3. Implement stdlib-only emitter; default minimal mode; full detail requires explicit flag/config supplied by LimitGlow integration.
4. Run Python tests; expected PASS.
5. Document exact Hermes hook/plugin wiring only after inspecting the installed Hermes docs/skill at implementation time; do not invent hook names.
6. Commit: `feat: add Hermes LimitGlow event emitter`.

## Task 15: Implement activity store, glow, and privacy rendering

**Objective:** Render Hermes status and enforce all four privacy modes.

**Files:**
- Create: `Sources/LimitGlowCore/State/ActivityStore.swift`
- Create: `Sources/LimitGlowCore/UI/ActivityPresentation.swift`
- Create: `Sources/LimitGlowApp/Views/HermesActivityView.swift`
- Create: `Sources/LimitGlowApp/Views/PrivacyWarningView.swift`
- Modify: `CompactView.swift`, `ExpandedView.swift`
- Test: `Tests/LimitGlowCoreTests/ActivityPresentationTests.swift`

**Steps:**
1. Write failing tests: minimal hides model/tool/summary/detail; standard shows model/tool; contextual shows summary; full shows detail; completed auto-clears; offline gray.
2. Implement presentation filter before data reaches views; never persist detail.
3. Implement pulse/approval/check/error visuals and first-enable Full warning.
4. Run tests/build; expected PASS.
5. Replay fake events and capture screenshots for all four modes.
6. Commit: `feat: show privacy-aware Hermes activity`.

**Gate M2:** Swift and Python tests pass; fixture replay proves socket/SSE and every privacy mode.

## Task 16: Build settings and launch-at-login

**Objective:** Persist non-secret preferences and control provider/display/activity behavior.

**Files:**
- Create: `Sources/LimitGlowCore/State/SettingsStore.swift`
- Create: `Sources/LimitGlowApp/Views/SettingsView.swift`
- Create: `Sources/LimitGlowApp/Services/LaunchAtLoginService.swift`
- Test: `Tests/LimitGlowCoreTests/SettingsStoreTests.swift`

**Steps:**
1. Write failing tests for defaults, round-trip persistence, privacy-mode downgrade, polling clamps, no credential fields.
2. Implement UserDefaults-backed settings and `SMAppService` adapter.
3. Build Settings UI: provider toggles, intervals, privacy selector, display selector, hover/click, launch at login.
4. Run tests/build; expected PASS.
5. Verify relaunch preserves settings and launch item status reflects system state.
6. Commit: `feat: add LimitGlow settings and login item`.

## Task 17: Spike and implement read-only local credential adapters

**Objective:** Reliably use existing Claude Code and Codex CLI sessions without copying or mutating credentials.

**Files:**
- Create: `docs/research/local-session-auth.md`
- Create: `Sources/LimitGlowCore/Credentials/CredentialReader.swift`
- Create: `Sources/LimitGlowCore/Credentials/ClaudeSessionReader.swift`
- Create: `Sources/LimitGlowCore/Credentials/CodexSessionReader.swift`
- Test: `Tests/LimitGlowCoreTests/CredentialReaderTests.swift`

**Steps:**
1. Inspect installed official CLI behavior and local files with names/values redacted. Record exact paths/formats, permissions, refresh ownership, and failure modes in the research doc. Do not print token contents.
2. Check current upstream CodexBar implementation and official provider docs; cite commit/URL/date.
3. Write failing tests using synthetic temporary credential fixtures for available/absent/expired/malformed cases and ensure source files remain byte-identical.
4. Implement protocol + readers. Return ephemeral authorization values; no persistence/logging.
5. Run tests; expected PASS; compare fixture hashes before/after.
6. Commit: `feat: read local AI sessions without mutation`.

## Task 18: Wire real providers and verify local sessions

**Objective:** Connect credential readers to providers and prove correct read-only behavior.

**Files:**
- Modify: `LimitGlowApp.swift`, `UsageStore.swift`, provider files
- Create: `artifacts/manual/m3/verification.md` (gitignored or redacted before commit)

**Steps:**
1. Add integration tests with fake readers and HTTP client; verify credentials are passed only in request scope.
2. Run full tests; expected PASS.
3. Launch app against local sessions. Record status codes, timestamps, parsed percentages/reset times, and source-file hashes—never token values.
4. Verify credential files unchanged before/after.
5. If a provider is unavailable, record exact absence/expiry reason and verify UI instruction instead of claiming success.
6. Commit: `feat: connect local Claude and Codex usage`.

**Gate M3:** providers refresh or honestly report unavailable; local credential hashes unchanged; no secrets in logs or Git.

## Task 19: Harden multi-display, lifecycle, and accessibility

**Objective:** Handle real macOS lifecycle and make the UI usable without relying only on color.

**Files:**
- Modify: window/UI/store files
- Create: `Tests/LimitGlowCoreTests/AccessibilityPresentationTests.swift`
- Create: `docs/testing/manual-matrix.md`

**Steps:**
1. Add tests for text labels/symbol states and Reduce Motion behavior.
2. Implement VoiceOver labels, keyboard-open settings, Reduce Motion alternatives, high-contrast symbols.
3. Execute matrix: built-in, external, display attach/detach, fullscreen, Stage Manager, light/dark, Reduce Motion, wake/sleep.
4. Fix all P0/P1 issues; rerun full tests/build.
5. Commit: `fix: harden display lifecycle and accessibility`.

## Task 20: Documentation, privacy, license, and security scan

**Objective:** Make repository auditable and safe to install.

**Files:**
- Create: `README.md`
- Create: `SECURITY.md`
- Create: `PRIVACY.md`
- Create: `CONTRIBUTING.md`
- Modify: `LICENSE`

**Steps:**
1. Document exact supported features/non-goals, local session behavior, endpoints, Hermes setup, privacy modes, build steps, and uninstall cleanup.
2. Search repository for secret patterns and private paths; expected no token values.
3. Run `swift test`, `swift build`, Python tests; expected PASS.
4. Commit: `docs: add LimitGlow usage privacy and contribution guides`.

## Task 21: Package reproducible v0.1.0 release

**Objective:** Produce a signed/notarized DMG when credentials exist, otherwise a clearly labeled local development artifact without false claims.

**Files:**
- Create: `scripts/build-release.sh`
- Create: `scripts/package-dmg.sh`
- Create: `.github/workflows/ci.yml`
- Create: `Casks/limitglow.rb` (or separate tap repo during release)
- Create: `CHANGELOG.md`

**Steps:**
1. Add CI for `swift test`, `swift build`, Python unittest, formatting/lint, and secret scan.
2. Write release scripts with explicit `MACOSX_DEPLOYMENT_TARGET=26.0`, deterministic paths, app bundle validation, optional Developer ID signing/notarization.
3. Build clean from clone; verify app bundle launches, version is `0.1.0`, minimum OS is 26, and DMG hash is recorded.
4. If signing credentials are unavailable, stop before public release; do not instruct users to bypass Gatekeeper with `xattr`/`curl | bash`. Use GitHub source build until notarization is available.
5. Validate cask with `brew audit --cask limitglow` and local install test.
6. Commit: `build: prepare LimitGlow v0.1.0 release`.

**Gate M4:** clean clone tests/build pass; artifact metadata/hash verified; no P0/P1 findings; release path matches actual signing state.

---

## Final verification checklist

Run from `~/Public/Project/limitglow`:

```bash
swift test
swift build -c release
python3 -m unittest Tools/hermes/test_limitglow_emit.py -v
git diff --check
git status --short
```

Expected: all tests PASS, release build PASS, Python tests PASS, no whitespace errors, clean working tree.

Then verify manually:

- Claude/Codex cards show honest `live`, `stale`, or `unavailable` status.
- Reset times are correct and never negative.
- Hermes events move through every state and time out to offline.
- Minimal/standard/contextual/full visibility matches §7 of the design exactly.
- Credential source files are unchanged after refresh.
- No tokens, prompts, or tool details persist in logs/UserDefaults.
- Built-in and external/virtual-notch geometry works across Spaces/fullscreen.
- Launch at login can be enabled and disabled cleanly.
