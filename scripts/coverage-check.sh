#!/usr/bin/env bash
#
# Wise Flyer app-logic coverage gate (ratchet).
#
# Runs the hermetic unit suite (WiseFlyerTests — no UI tests) with code
# coverage enabled, computes APP-LOGIC line coverage, and FAILS (exit 1) if
# it drops below MIN_COVERAGE. Raise MIN_COVERAGE as coverage grows; never
# lower it.
#
# APP-LOGIC coverage = covered/executable lines over all non-test targets,
# deduplicated per source file (Shared/ compiles into the app AND the
# WiseFlyerMessages appex; each file counts once, at its best-covered
# instance), MINUS the explicit exclusions below. Exclusions are explicit
# by design — never silent:
#   - test bundles (WiseFlyerTests.xctest, WiseFlyerUITests.xctest)
#   - SwiftUI/UIKit view bodies + app shell (Shared/Views/,
#     WiseFlyer/src/Views/, WiseFlyer/src/Attack/Views/,
#     WiseFlyer/src/Controllers/, AppDelegate, WiseFlyerApp): coverage
#     there comes incidentally from the test HOST app launching —
#     nondeterministic run-to-run, unusable under a ratchet
#   - Shared/Scenes/ (SpriteKit nodes: Scene, BirdNode, GhostOwlNode,
#     FireworksNode, AttackScene, SKScrollingNode): rendering, exercised
#     visually
#   - WiseFlyer/src/CrossPlay/RaceView.swift + RaceScene.swift (cross-play race
#     SwiftUI chrome + SpriteKit view layer: same category as src/Views and
#     Shared/Scenes — rendering, exercised visually / by the live cross-play
#     check). The logic behind them COUNTS: RaceModel, RaceSession, RaceWire and
#     WFSim have direct tests (golden parity, mock-relay lobby/host-migration).
#   - Shared/Audio/ (MusicPlayer): AVFoundation wrapper
#   - WiseFlyerMessages/ target-local sources (MessagesViewController,
#     iMessageGameplayController, iMessageMatchProvider): MSMessage /
#     extension chrome — requires a Messages host
#   - generated code (*/DerivedSources/*, *GeneratedAssetSymbols*)
#   - Swift packages (*/SourcePackages/*: MillerKit). Not app code, but
#     xccov can list their files under the app target
# AttackMatchManager.swift + GameCenter.swift COUNT since 2026-10-13: the
# manager's GameKit calls sit behind injectable seams and the tests drive them
# with GKTurnBasedMatch/GKTurnBasedParticipant/GKPlayer subclasses. Only the
# authenticate handler, the matchmaker/leaderboard UI presentation and
# registerForEvents-style system calls stay uncovered.
# Everything in Shared/Models, Shared/Helpers, Shared/Engine,
# src/Models, and src/Attack/Models COUNTS. AttackMatchCoder, PipeGenerator,
# GamePhysics, SecureStorage and AppStoreRatingManager — the former 0%/35%
# gaps — have direct tests since 2026-10-05.
#
# NOT measured here: the WiseFlyerMessages appex sources. They are tested by
# the separate WiseFlyerMessagesTests bundle (soren suite `messages`), which
# compiles Shared/ + WiseFlyerMessages/ itself; this gate runs WiseFlyerTests.
#
# Skips cleanly (exit 0) when no iOS simulator runtime is available, so an
# archive-only pipeline stays green.
#
# Env:
#   MIN_COVERAGE   gate threshold, integer percent (default: ratchet below)

set -euo pipefail

# On the owner's Mac the simulator gate runs in the silent Tart guest, never on the host:
# gate-in-guest (~/.local/bin) syncs this repo to the guest and re-runs this very script there.
# GATE_LOCAL=1 forces a local run; CI / machines without the helper run locally as before.
if [[ -z "${GATE_IN_GUEST:-}" && -z "${GATE_LOCAL:-}" && -x "$HOME/.local/bin/gate-in-guest" ]]; then
  exec "$HOME/.local/bin/gate-in-guest" "$0" "$@"
fi

# In the QA guest the build output belongs on the data disk.
if [[ -n "${GATE_IN_GUEST:-}" && -d /Volumes/QA/tmp ]]; then
  export TMPDIR=/Volumes/QA/tmp/wiseflyer-gate/tmp/
  mkdir -p "$TMPDIR"
  export WISEFLYER_COVERAGE_DD="${WISEFLYER_COVERAGE_DD:-/Volumes/QA/tmp/wiseflyer-gate/cov-dd}"
fi

# ── The ratchet. Only raise, never lower. ──
# Measured 74.1% app-logic on 2026-06-11 (after PortableAttackMatch +
# MatchDataSigning tests lifted those files from 0%), then 92.6% on
# 2026-10-05 (AttackMatchCoder, SecureStorage, PipeGenerator/GamePhysics,
# AppStoreRatingManager, Score GC-off paths). MIN sits ~2% under the
# measurement to absorb host-app-launch noise. 2026-10-13: AttackMatchManager
# + GameCenter joined the gate (93.3% measured with them) -> MIN 91.
MIN_COVERAGE="${MIN_COVERAGE:-91}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCHEME="WiseFlyer"
TEST_TARGET="WiseFlyerTests"
# Persistent build folder (not /tmp, which a reboot wipes → cold rebuild).
# One folder per checkout, so a git worktree never shares the build database.
DD="${WISEFLYER_COVERAGE_DD:-$HOME/Library/Developer/Xcode/DerivedData/Soren/wise-flyer-coverage-$(printf '%s' "$ROOT" | shasum | cut -c1-8)}"
XCRESULT="/tmp/wiseflyer-coverage-$$.xcresult"

echo "=== Wise Flyer app-logic coverage gate (min ${MIN_COVERAGE}%) ==="

# Pin to the dedicated Wise Flyer sim when it exists; otherwise auto-pick, but
# NEVER an iPhone Duo (those two sims are a shared capture rig).
DEDICATED_ID="A2CCBE34-7BDA-4FEE-BBCC-82E383106BB9"
if xcrun simctl list devices available 2>/dev/null | grep -q "$DEDICATED_ID"; then
    DEST="platform=iOS Simulator,id=$DEDICATED_ID"
    SIM_NAME="Wise Flyer UI iPhone 17 Pro"
else
    # Select by UDID: simulator names are not unique on this machine (several "iPhone 17 Pro" and "iPhone 18 Pro Max"),
    # and a name match can resolve to a device xcodebuild rejects. Prefer an already-booted iPhone, never a Duo.
    pick_udid() { grep -E '^\s+iPhone' | grep -v 'Duo' | head -1 | grep -oE '\([0-9A-F-]{36}\)' | tr -d '()' || true; }
    SIM_UDID="$(xcrun simctl list devices booted available 2>/dev/null | pick_udid)"
    SIM_UDID="${SIM_UDID:-$(xcrun simctl list devices available 2>/dev/null | pick_udid)}"
    SIM_NAME="${SIM_UDID:+iPhone $SIM_UDID}"
    DEST="platform=iOS Simulator,id=$SIM_UDID"
fi
if [ -z "$SIM_NAME" ]; then
    echo "  no iOS simulator available → skipping coverage gate (exit 0)."
    exit 0
fi
echo "  simulator: $SIM_NAME"

rm -rf "$XCRESULT"
cd "$ROOT"
LOG="/tmp/wiseflyer-coverage-$$.log"
if ! xcodebuild test \
        -project "WiseFlyer.xcodeproj" \
        -scheme "$SCHEME" \
        -only-testing:"$TEST_TARGET" \
        -destination "$DEST" \
        -enableCodeCoverage YES \
        -parallel-testing-enabled NO \
        -derivedDataPath "$DD" \
        -resultBundlePath "$XCRESULT" \
        CODE_SIGN_IDENTITY="" CODE_SIGNING_REQUIRED=NO \
        > "$LOG" 2>&1; then
    echo "  UNIT TESTS FAILED — log: $LOG"
    tail -30 "$LOG"
    exit 1
fi
echo "  unit suite passed."

xcrun xccov view --report --json "$XCRESULT" > "/tmp/wiseflyer-coverage-$$.json"

python3 - "$MIN_COVERAGE" "/tmp/wiseflyer-coverage-$$.json" << 'PYEOF'
import json, fnmatch, sys
min_cov = float(sys.argv[1])
d = json.load(open(sys.argv[2]))
EXCLUDE = [
    "*/WiseFlyerTests/*", "*/WiseFlyerUITests/*",
    "*/Shared/Views/*", "*/Shared/Scenes/*",
    "*/WiseFlyer/src/Views/*", "*/WiseFlyer/src/Attack/Views/*",
    "*/WiseFlyer/src/Controllers/*",
    "*/WiseFlyer/AppDelegate.swift", "*/WiseFlyer/WiseFlyerApp.swift",
    "*/WiseFlyer/src/CrossPlay/RaceView.swift", "*/WiseFlyer/src/CrossPlay/RaceScene.swift",
    "*/Shared/Audio/*",
    "*/WiseFlyerMessages/*",
    "*/DerivedSources/*", "*GeneratedAssetSymbols*",
    "*/SourcePackages/*",
    # Sibling Tether package (TetherKit, with its own tests) is shared cross-play transport, not Wise Flyer app logic.
    "*/Tether/swift/*",
    # Vendored MillerSuite (tested in its own repo) and the StoreKit/keychain glue of the Suite screen.
    # The screen's rules (src/Suite/SuiteGate.swift) count.
    "*/Packages/MillerSuite/*", "*/WiseFlyer/src/Suite/SuiteShop.swift",
    # The shop's screens and StoreKit calls (exercised by ShopUITests with a local store), and the
    # looks' SpriteKit nodes. The rules (LookCatalog, FlyerAccess, Loadout, FlightLook) count.
    "*/WiseFlyer/src/Shop/Views/*", "*/WiseFlyer/src/Shop/FlyerShop.swift",
    "*/Shared/Looks/LookEffects.swift", "*/Shared/Looks/MapBackdrop.swift",
]
files = {}
for t in d["targets"]:
    if t["name"].endswith("Tests.xctest"):
        continue
    for f in t["files"]:
        p = f["path"]
        if any(fnmatch.fnmatch(p, pat) for pat in EXCLUDE):
            continue
        prev = files.get(p)
        if prev is None or f["coveredLines"] > prev["coveredLines"]:
            files[p] = f
cov = sum(f["coveredLines"] for f in files.values())
ex = sum(f["executableLines"] for f in files.values())
pct = 100.0 * cov / ex if ex else 0.0
print(f"  app-logic coverage: {pct:.2f}% ({cov}/{ex} lines, {len(files)} files)")
print(f"  raw total (no exclusions): {d['lineCoverage']*100:.2f}%")
if pct < min_cov:
    print(f"  FAIL: below MIN_COVERAGE={min_cov:.0f}%")
    worst = sorted(files.values(), key=lambda f: f["lineCoverage"])[:8]
    for f in worst:
        print(f"    {f['lineCoverage']*100:5.1f}%  {f['path'].rsplit('/',1)[-1]}")
    sys.exit(1)
print(f"  OK: >= MIN_COVERAGE={min_cov:.0f}%")
PYEOF

rm -rf "$XCRESULT" "/tmp/wiseflyer-coverage-$$.json" "$LOG"
echo "=== coverage gate passed ==="
