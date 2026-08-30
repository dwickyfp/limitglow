# LimitGlow Anti-Slop Engineering Policy

Derived from [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) (MIT), adapted for this repository. Applies **DURING** development through final review, per owner decision (2026-08-30).

## Scope

All code, comments, UI, motion, copy (README, release notes, in-app text), and interaction behavior. It is a **filter, not a style guide**: no prescribed colors or layouts. Product direction comes from `docs/specs/2026-08-30-limitglow-design.md`.

## Hard rules (absolute)

1. No placeholder or fake data in production code paths: no invented usage numbers, fake reset times, or mock providers wired into the real app. Mocks exist only in tests/previews and must be visibly labeled.
2. No decorative motion: every animation must encode state (thinking pulse, approval amber, completion check, error red). If removing it loses no meaning, remove it.
3. No comment slop: comments must carry information the code cannot (why, constraints, gotchas). Never restate the obvious (`// set the value`). No banner/section-comment decoration.
4. No generic naming: no `Manager`, `Helper`, `Utils`, `Data2`, `handleStuff`. Names state the domain: `ClaudeStatuslineParser`, `SnapshotCache`, `RefreshPolicy`.
5. No dead abstractions: no protocols, options, or "future" parameters without a current consumer (YAGNI).
6. No silent failure: every error path has an honest user-visible state (`stale`, `unavailable`, grey Hermes dot) — never a fake success.
7. No copy slop: no "Powerful", "Supercharge", "Revolutionize", "AI-powered magic", emoji-stuffed strings, or fake stats in any user-facing text.

## Purpose gate (technique allowed, reason required)

Any of the following must state its product reason in code review:

- A gradient, glow, or glass material treatment
- A haptic/sound/scale animation
- An extra settings option
- A wrapper/indirection layer
- A third-party dependency

## LimitGlow-specific direction

- Native macOS 26 Liquid Glass semantics; never fake glass with stacked blurs on macOS 26.
- The collapsed notch is glanceable: two rings + one Hermes glow, nothing else.
- Ring colors are state, not decoration: normal → amber >80% → red >95%; dashed = stale.
- Hermes glow only animates when Hermes is actually active; idle is visually quiet.
- Honest availability: if Claude/Codex/Hermes is not connected, the UI says so plainly.

## Delivery gate (per milestone)

Before any UI/behavior/copy milestone is accepted, the quality reviewer returns:

```
Core hard-gate status:    PASS/FAIL (+violations)
Purpose-gate violations:  list or none
Comment/naming hygiene:   findings or none
State-honesty coverage:   live/stale/unavailable/error verified
Verdict:                  PASS or FAIL
```

A FAIL verdict blocks task completion. Fixes are re-reviewed before proceeding.

## Provenance

Upstream MIT license snapshot and full rule set (R-01–R38) are referenced in the orchestrator's skill library (`software-development/antislop`). This file is the repo-enforceable subset; conflicts resolve in favor of the upstream core unless the design spec overrides.
