# Changelog

All notable changes to Wise Flyer are documented here.

## [1.8.0] — Unreleased

OS 26 adoption pass.

### Fixed
- **Local best score no longer resets when Game Center is off.**
  `Score.bestScore` overwrote the local best with Game Center's value even
  when GC is disabled (which returns 0), so players without Game Center had
  their best wiped every game and saw a false "new best" each run. It now
  keeps the higher of the two.
- **Ghost replays record at the documented 15 Hz.** A floating-point
  boundary miss in `GhostRecorder` dropped the effective sample rate to
  ~12 Hz; a half-frame epsilon restores it.
- **The unit-test suite runs again.** The shared scheme pointed at a deleted
  test target, the test bundle still used SprityBirdInSwift-era host paths,
  Debug builds had `ENABLE_TESTABILITY = NO`, and 5 of 6 test files on disk
  weren't in the target. All repaired — 90 tests, 0 failures, ~27s.

### Changed
- **Leaderboards now open via `GKAccessPoint.trigger`** — the iOS 26
  replacement for the deprecated `GKGameCenterViewController`; removes all
  the deprecation-suppression shims around the old delegate flow.

### Notes
- **PermissionKit not needed: no custom communication surface.** Attack-mode
  matchmaking is the system `GKTurnBasedMatchmakerViewController` /
  `GKTurnBasedMatch.find`, and the iMessage extension only rides existing
  conversations — no in-app chat or custom invite UI to gate.
- **Liquid Glass**: no `UIDesignRequiresCompatibility` opt-out has ever been
  set; the app adopts the system appearance as built with the 26 SDK.
- **Age rating**: content audit (solo flap, Attack turn-based duels with
  ghost replays, iMessage turns) found nothing age-sensitive — no Declared
  Age Range gate required.

## [1.7.0] — 2026-06-10 (build 1.0.42)

### Changed
- **Game and HUD scale by window, not device.** The scene's 2× iPad scale
  and the Attack-mode HUD's `DeviceScale.factor` were keyed off the device
  idiom, so a small resizable iPadOS window still rendered everything at 2×
  and overflowed. The scene now derives its scale from the scene size
  (≥700pt min dimension → 2×, else the iPhone-tuned 1×; Mac stays 3×) and
  the SwiftUI HUD keys off the horizontal size class (compact windows → 1×).
  The iMessage extension's `forcePhoneScale` override still works and is now
  mostly redundant.
