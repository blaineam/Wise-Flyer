// soren.config.mjs — QA suites for Wise Flyer.
//
// Run locally:   node ../../_shared/soren/soren.mjs run "Wise Flyer"
//                node ../../_shared/soren/soren.mjs run "Wise Flyer" ios
//                node ../../_shared/soren/soren.mjs doctor "Wise Flyer"
//
// Soren (🦉, the QA counterpart to Rocket) lives in _shared/soren and is
// pluggable per project via this file. See _shared/soren/docs/config.md.
//
// ── WHY `root` IS SET EXPLICITLY ──────────────────────────────────────────────
// This repo is NESTED: the git root is "<Apps>/Wise Flyer/Wise Flyer", one level
// below the folder Soren discovers by name. Soren's discovery only scans
// "<Apps>/<Name>/soren.config.mjs", so a one-line re-export shim sits at
// "<Apps>/Wise Flyer/soren.config.mjs" pointing here. When the config is loaded
// THROUGH that shim, Soren's default ("root = the config file's directory")
// would resolve to the outer folder and every relative path below would be off
// by one. Pinning `root` to THIS file's own directory makes the config correct
// no matter which of the two paths it is loaded from.
//
// ── SHAPE OF THIS REPO ───────────────────────────────────────────────────────
// Targets: WiseFlyer (app), WiseFlyerMessages (iMessage appex), and three test
// bundles — WiseFlyerTests (hosted unit tests, @testable import WiseFlyer),
// WiseFlyerMessagesTests (compiles Shared/ + WiseFlyerMessages/ sources
// directly, because an appex cannot be @testable-imported; hosted in
// WiseFlyer.app for a real keychain) and WiseFlyerUITests (XCUITest smoke).
// Shared schemes: WiseFlyer (→ WiseFlyerTests), WiseFlyerMessagesTests and
// WiseFlyerUITests; SprityBirdInSwift / WiseFlyerMessages are vestigial user
// schemes. The .xcodeproj is hand-maintained and committed — there is no
// project.yml — so no `xcodegen` flag is needed.
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

export default {
  name: 'Wise Flyer',
  root: dirname(fileURLToPath(import.meta.url)),
  suites: {
    // ── THE primary correctness gate. WiseFlyerTests is a hermetic unit bundle
    //    (no UI tests): AttackMatchTests, AttackMatchCoderTests (GC match
    //    data codec incl. the cross-device decode bug, XCTExpectFailure),
    //    AttackMatchManagerTests, PortableAttackMatch(Hardening)Tests (the
    //    peer-authored payload model — the security-relevant one),
    //    SecureStorage/MatchDataSigningTests, GhostReplayDataTests,
    //    SceneGameplay/SceneMechanics/AttackScene/GhostOwlNodeTests,
    //    PipeGeneratorTests, GameViewModel/DeepLink/GameCenter/AppStoreRating
    //    tests, ScoreTests, SeededRandomTests. ~240 tests.
    //
    //    SIGNING IS REQUIRED — this is not optional tidiness. Soren defaults to
    //    CODE_SIGNING_ALLOWED=NO, and under an unsigned build
    //    `testMatchDataSigningRoundtripAndTamperRejection` FAILS. Why:
    //    MatchDataSigning.signingKey is a COMPUTED property that hits the
    //    keychain via SecureStorage on every single access. An unsigned test
    //    host has no keychain entitlement, so SecItemAdd/SecItemCopyMatching
    //    fail, and the getter falls through to "generate a fresh 32-byte random
    //    key" — a DIFFERENT key for sign() than for verify(). The HMAC then
    //    mismatches and the test reports tamper. The code under test is fine;
    //    the unsigned environment is the bug. Signing with the team makes the
    //    keychain real and the suite goes green (verified: 2026-07-18).
    //
    //    Subtle but important: this is NOT the same as what the repo's own
    //    scripts/coverage-check.sh does. That script passes
    //    CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO, which still produces an
    //    ad-hoc-signed binary that HAS a keychain access group — so the suite
    //    passes there. Soren's default is CODE_SIGNING_ALLOWED=NO, which
    //    produces a genuinely unsigned binary with no entitlements at all, and
    //    that is what starves the keychain. Do not "simplify" this back to
    //    unsigned; it will go red for a reason that has nothing to do with the
    //    code under test.
    ios: {
      type: 'xcodebuild-test',
      project: 'WiseFlyer.xcodeproj',
      scheme: 'WiseFlyer',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      signing: { team: '8ZVSPZYSVF' },
      description: 'iOS unit tests (WiseFlyer scheme → WiseFlyerTests)',
      tags: ['regression'],
    },

    // ── The coverage RATCHET — a genuinely separate gate from `ios`.
    //    scripts/coverage-check.sh re-runs the SAME WiseFlyerTests suite with
    //    coverage enabled, dedupes Shared/ (it compiles into both the app and
    //    the appex), applies the explicit exclusion list documented at the top
    //    of the script, and FAILS below MIN_COVERAGE (72 as of 2026-06-11,
    //    measured 74.1%). This is exactly what .local-ci.conf runs as
    //    PREBUILD_CMD before every archive, so wiring it here keeps
    //    `soren run "Wise Flyer"` and the release pipeline in agreement.
    //
    //    COST NOTE: it does re-execute a full simulator test run, so
    //    `soren run "Wise Flyer" ios` is the fast inner loop; the full run is
    //    the pre-release one.
    //
    //    CAVEAT worth knowing: the script exits 0 ("skips cleanly") when no iOS
    //    simulator runtime is available, so a green here on a runtime-less host
    //    means "not measured", not "72%+". On this machine simulators exist, so
    //    it measures for real.
    coverage: {
      type: 'cmd',
      cmd: './scripts/coverage-check.sh',
      description: 'app-logic coverage ratchet (fails under MIN_COVERAGE=90)',
    },

    // ── The iMessage extension (WiseFlyerMessages) — its own platform surface
    //    with its own match engine (iMessageMatchProvider), gameplay view model
    //    and peer-payload URL handling. WiseFlyerMessagesTests compiles the
    //    appex sources + Shared/ directly and is hosted in WiseFlyer.app.
    //    SIGNED for the same keychain reason as `ios` (SecureStorage player
    //    IDs, MatchDataSigning). In `migration` because it decodes persisted
    //    pending-attempt / saved-match / pending-result state from UserDefaults.
    messages: {
      type: 'xcodebuild-test',
      project: 'WiseFlyer.xcodeproj',
      scheme: 'WiseFlyerMessagesTests',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      signing: { team: '8ZVSPZYSVF' },
      description: 'iMessage appex unit tests (WiseFlyerMessagesTests)',
      tags: ['regression'],
    },

    // ── XCUITest smoke of the game shell: Get Ready → play → game over, the
    //    (i) button opening About WITHOUT starting a round (the HUD
    //    touch-reservation fix), ATTACK button + wiseflyer://attack deep link
    //    opening the Attack menu, the staged game-over panel. Every launch
    //    passes -WiseFlyerScreenshotScene so Game Center auth is skipped — no
    //    network/account dependency. ~2 min; opt-in (tag `ui`), NOT in
    //    requireGreen until it has a stable track record. Do not run it on a
    //    simulator another session is driving: two UI runners on one device
    //    steal each other's taps (seen 2026-10-05).
    ui: {
      type: 'xcodebuild-test',
      project: 'WiseFlyer.xcodeproj',
      scheme: 'WiseFlyerUITests',
      destination: 'platform=iOS Simulator,name=iPhone 17 Pro',
      signing: { team: '8ZVSPZYSVF' },
      description: 'XCUITest smoke (WiseFlyerUITests)',
      tags: ['ui'],
    },

    // ── String catalog gate: every Shared/Localizable.xcstrings key has a
    //    translated value for the 8 store locales, and format specifiers match
    //    the source by argument POSITION (swapped %@/%lld crash at runtime).
    l10n: {
      type: 'cmd',
      cmd: 'node',
      args: ['scripts/check-xcstrings.mjs', '--self-test'],
      description: 'xcstrings: 8 locales translated, placeholder parity',
      tags: ['regression'],
    },
  },

  // NOTE 1 — WiseFlyerMessages is covered by the `messages` suite (above).
  // Its coverage is NOT part of the `coverage` ratchet, which measures the
  // WiseFlyerTests run only.
  //
  // NOTE 2 — the `SprityBirdInSwift` scheme is intentionally NOT declared. It is
  // a leftover from the upstream Objective-C→Swift Flappy Bird port this project
  // grew out of; it is not part of the shipped app and gating on it would be
  // noise.
  //
  // NOTE 3 — WiseFlyerUITests now has a real target + scheme (the `ui` suite).
  // WiseFlyerCore/ and WiseFlyerCoreTests/ are still ORPHANS: tracked in git,
  // referenced nowhere in the project. WiseFlyerCore's models moved into
  // Shared/ — but its PortableAttackMatch.validate() did NOT (see the
  // expected-failure tests in PortableAttackMatchHardeningTests).
  //
  // NOTE 4 — no `ipad` / `mac` suites. The unit tests are idiom-agnostic
  // (scaling is keyed off scene size, tested directly in GameViewModelTests),
  // so an iPad run would only re-prove the same logic for another simulator
  // boot. A `mac` (Designed for iPad) suite was not added: ASC availability on
  // Apple Silicon Macs could not be confirmed from the API, and a native Mac
  // test host would run against the owner's real keychain/UserDefaults for
  // com.cenode.TechyOwlFlyer (the tests rotate the HMAC key and write
  // scores) — it needs its own bundle ID first.

  // `soren migrate "Wise Flyer"` — the unit suite carries the payload/model
  // invariants (PortableAttackMatch validation, match coding) that must survive
  // a version bump, including decoding older on-device match data.
  migration: ['ios', 'messages'],

  release: { requireGreen: ['ios', 'coverage', 'messages', 'l10n'] },
};
