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
// `xcodebuild -list -project WiseFlyer.xcodeproj` reports three targets —
// WiseFlyer, WiseFlyerTests, WiseFlyerMessages — and three schemes:
// SprityBirdInSwift (a vestigial scheme from the upstream Flappy Bird port this
// started as; it builds nothing this project ships), WiseFlyer, and
// WiseFlyerMessages. The WiseFlyer scheme's test action contains exactly one
// testable: WiseFlyerTests. The .xcodeproj is hand-maintained and committed —
// there is no project.yml — so no `xcodegen` flag is needed.
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

export default {
  name: 'Wise Flyer',
  root: dirname(fileURLToPath(import.meta.url)),
  suites: {
    // ── THE primary correctness gate. WiseFlyerTests is a hermetic unit bundle
    //    (no UI tests): AttackMatchTests, PortableAttackMatchTests (the
    //    peer-authored payload model — the security-relevant one),
    //    GhostReplayDataTests, SceneGameplayTests, ScoreTests, SeededRandomTests.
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
      description: 'app-logic coverage ratchet (fails under MIN_COVERAGE=72)',
    },
  },

  // NOTE 1 — WiseFlyerMessages has NO suite of its own on purpose. The appex is
  // embedded in the WiseFlyer app target, so the `ios` suite already compiles it
  // as a dependency; a separate build gate would only re-prove the same thing.
  //
  // NOTE 2 — the `SprityBirdInSwift` scheme is intentionally NOT declared. It is
  // a leftover from the upstream Objective-C→Swift Flappy Bird port this project
  // grew out of; it is not part of the shipped app and gating on it would be
  // noise.
  //
  // NOTE 3 — WiseFlyerUITests/ and WiseFlyerCore/ exist on disk and are TRACKED
  // IN GIT, but neither is referenced anywhere in WiseFlyer.xcodeproj (grep the
  // pbxproj: zero hits). They are orphans — WiseFlyerCore's models were moved
  // into Shared/ (Shared/Models/PortableAttackMatch.swift &c.) and the UI tests
  // never had a target. Declaring a suite for either would run NOTHING while
  // reporting green, which is worse than no suite at all. If the UI tests are
  // ever revived they need a real target in the project first.

  // `soren migrate "Wise Flyer"` — the unit suite carries the payload/model
  // invariants (PortableAttackMatch validation, match coding) that must survive
  // a version bump, including decoding older on-device match data.
  migration: ['ios'],

  release: { requireGreen: ['ios', 'coverage'] },
};
