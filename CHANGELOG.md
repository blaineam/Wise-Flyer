# Changelog

All notable changes to Wise Flyer are documented here.

## [Unreleased]

### Fixed
- A plan bought in another app now shows here with iCloud off, and one bought here shows there: the shared
  plan is read from and saved to both places it has been kept.
- Someone who already has a plan is no longer shown a price error or a retry button on the plans screen.

## [1.11.0] - 2026-12-30

Free to play, with optional purchases. Everyone who bought the app before keeps
everything, now and later.

### Added

- The classic game is free to level 25. There it waits in mid-air: endless
  levels fly on from the same spot, or the round lands with its score. Attack,
  races and the iMessage game have no limit.
- Looks: six maps (each with its own pipes, scrolling layers and weather), eight
  owl colors, twelve new birds, six pipe styles, six trails and six kinds of
  fireworks, with a live preview that plays itself. Maps can be shuffled every
  round. The bird's body, the gaps and the speed are the same in every look.
- Purchases: endless levels, twelve packs, and "Everything", which includes
  packs added later. Miller Suite, Player Won and Ultimate include all of it.
- A plans screen on MillerSuite's shared design.
- The app's privacy manifest now lists every system API it uses, for the app
  and its iMessage extension.
- Purchases: a refunded plan is recognised as refunded, and purchases are checked more strictly and stay valid over time.

### Changed

- Wise Flyer counts as both a game and a utility: it sells Miller Suite, Player
  Won and Ultimate.

## [1.10.7] - 2026-12-29 (not released)

### Added

- A Miller Suite screen, opened from the About sheet: Suite and Ultimate monthly
  and yearly plans and Ultimate Lifetime, with Restore purchases and Redeem
  offer code. Wise Flyer has no paid features; the plans unlock paid features in
  other apps, and nothing in the game changes. The row appears only when the App
  Store lists the plans or one is already owned.

## [1.10.5] - 2026-12-13

### Fixed

- Race: the results screen no longer appears on a guess. With a slow connection,
  a friend's taps or final score could arrive after your bird had died, and the
  results were shown (and kept) with a predicted score. Results now wait for each
  friend's final score and check it against the race you saw. If a friend's
  final score never arrives, the results appear after about ten seconds with a
  small question-mark marker on that score instead of presenting it as confirmed.

## [1.10.4] - 2026-12-09

### Security

- Game Center Attack: match data written by the opponent's device now decodes
  (the per-device HMAC tag could never verify there and its 32 bytes were then
  fed to the decompressor, so every opponent turn failed). Size cap and
  post-decode validation still apply to every payload.
- Match validation now also bounds scores, round numbers, round count, string
  lengths and ghost size to what the binary encoder can represent, so a
  hostile JSON link can no longer crash the app when it is re-encoded; both
  copies of the model (`Shared`, `WiseFlyerCore`) carry it. Ghost-replay clock
  clamps negative time instead of trapping.
- Match links decoded by the iMessage extension now run the same post-decode
  validation as the main app (the shipping `Shared` copy of the decoder had
  lost it), and oversized links are rejected before decompression.
- Race: a lobby peer can no longer grow memory or force unbounded re-simulation
  by flooding taps or repeated end messages (per-opponent cap, first end wins).

### Added

- **Race friends by link (cross-play).** A new RACE button on the title and
  game-over screens opens a lobby: share a link or QR code, and friends join
  from another iPhone or from any browser (including Android) with no app or
  account. Everyone races the same seeded pipes at once, sees the others as
  translucent live birds, and gets a ranked scoreboard at the end. Needs a
  connection only for this mode; the rest of the game stays fully offline.
  Built on the open-source Tether framework (TetherKit + a free relay).
  Race mode runs on a shared fixed-step 60 Hz integrator (so iOS and the web
  agree to the bit on every score); classic mode, Game Center and the iMessage
  Attack matches keep SpriteKit physics and are unchanged. See
  `docs/cross-play.md`.

## [1.10.1] - 2026-10-14

Optimized for iPhone Duo.

### Added

- **Optimized for iPhone Duo.** Wise Flyer plays on both the folded and the
  opened screen, with iPhone Duo App Store screenshots in all nine listing
  languages.

### Fixed

- **"Play on Game Center" from the iMessage app now opens the matchmaker.**
  The `wiseflyer://attack?startMatch=true` hand-off opened the Attack menu but
  never the Game Center matchmaker.
- **Corrupt ghost replays can no longer crash the game.** A malformed or
  tampered replay from an opponent (Game Center match data or the iMessage
  URL) could trap in the ghost interpolation; it now plays or is skipped safely.
- **A stale pending match result is cleared under the right key**, so it is no
  longer re-read every time the iMessage app opens.

### Changed

- Internal: DEBUG-only UI-test mode, testability seams and expanded unit,
  iMessage and UI test suites (no user-visible change).

## [1.8.0] — Unreleased

OS 26 adoption pass.

### Added
- **Code-coverage gate**: `scripts/coverage-check.sh` runs the hermetic
  WiseFlyerTests suite with coverage and fails local CI (`PREBUILD_CMD`
  in `.local-ci.conf`) if app-logic line coverage drops below 72%
  (measured 74.1%; ratchet -- raise as coverage grows, never lower).
  View bodies, SpriteKit scenes, GameKit orchestration
  (AttackMatchManager/GameCenter), audio, and the Messages-extension
  chrome are explicitly excluded; Shared models/helpers/engine and the
  attack-match model layer all count. Skips cleanly when no iOS
  simulator runtime is available.
- **PortableAttackMatch + MatchDataSigning tests**: 6 hermetic tests
  covering round turn logic, player/opponent lookup, A-T-T-A-C-K letter
  progression to match end, the compact binary iMessage serialization
  roundtrip (incl. the documented every-3rd-frame ghost downsample and
  garbage-input rejection), solo-match encoding, and HMAC-SHA256
  sign/verify with tamper rejection (PortableAttackMatch 0% -> 96.5%,
  MatchDataSigning 0% -> 92.3%; app-logic 22.3% -> 74.1%).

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
- **App Store screenshot pipeline rebuilt** (the live ASC set was from the
  pre-SwiftUI 1242×2688 era). The capture script now follows the shared
  `capture-lib.sh` convention — iPhone 17 Pro Max *and* iPad Pro 13" — and
  writes to `screenshots/<device>/` where `update-screenshots.sh` expects
  raws (the old script wrote to `docs/appstore-screenshots/` with broken
  nested paths and iPhone only). New deterministic, PII-free screenshot
  scenes: `gameplay` (staged mid-flight pipes + owl, fixed gap heights) and
  a seeded Attack menu with fictional opponents (Riley/Casey — Zap/Tri-Add
  demo-player convention); Game Center auth is skipped entirely under the
  `-WiseFlyerScreenshotScene` flag. Scene lineup mirrors the live listing:
  iPhone prepare → gameplay → Attack (replaces the retired UIKit "Rankings"
  scene) → game-over; iPad prepare → gameplay → game-over. New
  `WiseFlyer-ipad.monkr` frame; iPhone canvas fixed to 1284×2778 (the size
  `APP_IPHONE_65` actually accepts — it was 1320×2868, which ASC rejects).
  Framed sets rendered and ready; upload deferred until a 1.8.0 draft
  exists (1.7.0 is in review and must not be touched).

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
