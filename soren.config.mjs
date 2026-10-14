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
// WiseFlyerUITests (→ the UI bundle only); SprityBirdInSwift / WiseFlyerMessages are vestigial user
// schemes. The .xcodeproj is hand-maintained and committed — there is no
// project.yml — so no `xcodegen` flag is needed.
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { homedir } from 'node:os';
import { createHash } from 'node:crypto';

const ROOT = dirname(fileURLToPath(import.meta.url));

// Persistent build folder for a suite. Soren's default is /tmp, which macOS
// wipes on reboot, so the first run after every restart was a cold build.
// Like Soren's own default, a checkout outside ~/Documents (an agent's git
// worktree) gets its own folder: two xcodebuilds sharing one derived-data
// folder lock its build database and fail each other.
const checkoutTag = ROOT.startsWith(join(homedir(), 'Documents') + '/')
  ? '' : `-wt-${createHash('sha1').update(ROOT).digest('hex').slice(0, 8)}`;
const persistentDerivedData = (suite) =>
  join(homedir(), 'Library/Developer/Xcode/DerivedData/Soren', `wise-flyer-${suite}${checkoutTag}`);

export default {
  name: 'Wise Flyer',
  root: ROOT,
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
      // Pinned to the dedicated sim: cloning the shared 'iPhone 17 Pro' for parallel testing fails
      // ("device remained in Creating state") whenever many sims are booted.
      destination: 'platform=iOS Simulator,id=A2CCBE34-7BDA-4FEE-BBCC-82E383106BB9', // Wise Flyer UI iPhone 17 Pro (iOS 27.0)
      extraArgs: ['-parallel-testing-enabled', 'NO'],
      signing: { team: '8ZVSPZYSVF' },
      derivedDataPath: persistentDerivedData('ios'),
      coverageFloor: 35, // Soren single-suite figure (measured 35.7% on 2026-10-13)
      // No parallel-test device clones: cloning the shared, often-booted named
      // iPhone fails ('Failed to clone device ... remained in Creating state').
      extraArgs: ['-parallel-testing-enabled', 'NO'],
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
      description: 'app-logic coverage ratchet (fails under MIN_COVERAGE=91)',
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
      derivedDataPath: persistentDerivedData('messages'),
      coverageFloor: 39, // Soren single-suite figure (measured 39.4% on 2026-10-13)
      // No parallel-test device clones: cloning the shared, often-booted named
      // iPhone fails ('Failed to clone device ... remained in Creating state').
      extraArgs: ['-parallel-testing-enabled', 'NO'],
      description: 'iMessage appex unit tests (WiseFlyerMessagesTests)',
      tags: ['regression'],
    },

    // ── XCUITest of every app screen, iPhone + iPad (WiseFlyerUITests scheme,
    //    which holds ONLY the UI bundle — the `ios` gate stays unit-only).
    //    Every launch runs the DEBUG-only UI-test mode (`-UITestMode YES`,
    //    WiseFlyer/src/Views/UITestMode.swift): an isolated UserDefaults suite
    //    wiped per launch, no Game Center (auth, leaderboard, turn-based calls
    //    all skipped), no music, animations off, seeded pipes, and fictional
    //    attack matches (Riley/Casey from the screenshot rig plus Jordan,
    //    Morgan, Sam). Covers Get Ready → flight → crash → Game Over →
    //    restart, About, the Attack menu (signed-out, empty, error, quit
    //    alerts, matchmaker stub), Attack rounds (letter / tie / opponent
    //    letter / score set / match win / match loss / Leave Game?), the
    //    match-end cover, wiseflyer:// deep links, and the
    //    -WiseFlyerScreenshotScene routes the store rig depends on.
    //
    //    Dedicated simulators: two UI runners on one device steal each other's
    //    taps (seen 2026-10-05; on the shared "iPad Pro 13-inch (M5)" a run
    //    lost taps to other sessions' work), so each suite runs on its own
    //    "Wise Flyer UI …" device and shuts it down afterwards. If a device is
    //    missing: xcrun simctl create "Wise Flyer UI iPhone 17 Pro"
    //    com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro
    //    com.apple.CoreSimulator.SimRuntime.iOS-27-0 (same for the iPad with
    //    SimDeviceType.iPad-Pro-13-inch-M5-12GB) and update the id below.
    //    Opt-in (tag `ui`), NOT in requireGreen yet.
    'ui-iphone': {
      type: 'xcodebuild-test',
      project: 'WiseFlyer.xcodeproj',
      scheme: 'WiseFlyerUITests',
      destination: 'platform=iOS Simulator,id=A2CCBE34-7BDA-4FEE-BBCC-82E383106BB9', // Wise Flyer UI iPhone 17 Pro (iOS 27.0)
      signing: { team: '8ZVSPZYSVF' },
      shutdownSimulator: true,
      derivedDataPath: persistentDerivedData('ui-iphone'),
      coverageFloor: 43, // Soren single-suite figure (measured 44.5% on 2026-10-13)
      description: 'iPhone XCUITest (WiseFlyerUITests, UI-test mode fixtures)',
      tags: ['ui'],
    },
    'ui-ipad': {
      type: 'xcodebuild-test',
      project: 'WiseFlyer.xcodeproj',
      scheme: 'WiseFlyerUITests',
      destination: 'platform=iOS Simulator,id=108C069A-FAA6-4F6D-A2B5-42B21055BD70', // Wise Flyer UI iPad Pro 13-inch (M5) (iOS 27.0)
      signing: { team: '8ZVSPZYSVF' },
      shutdownSimulator: true,
      derivedDataPath: persistentDerivedData('ui-ipad'),
      description: 'iPad XCUITest (WiseFlyerUITests, regular-width 2x layouts)',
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
  // NOTE 3 — WiseFlyerUITests has a real target + scheme (the `ui-iphone` /
  // `ui-ipad` suites) and replaced the old orphan smoke files.
  // WiseFlyerCore/ and WiseFlyerCoreTests/ are still ORPHANS: tracked in git,
  // referenced nowhere in the project. WiseFlyerCore's models moved into
  // Shared/ — but its PortableAttackMatch.validate() did NOT (see the
  // expected-failure tests in PortableAttackMatchHardeningTests).
  //
  // NOTE 4 — no unit `ipad` suite and no `mac` suite. The unit tests are
  // idiom-agnostic (scaling is keyed off scene size, tested directly in
  // GameViewModelTests), so an iPad run would only re-prove the same logic;
  // the iPad LAYOUTS are covered by `ui-ipad`. A `mac` (Designed for iPad)
  // suite was not added: ASC availability on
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
