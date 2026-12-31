#!/usr/bin/env bash
#
# One Wise Flyer gate (ios | messages | ui-iphone | ui-ipad | l10n) in the silent QA guest, for Soren.
# On the owner's Mac this hands itself to gate-in-guest, which syncs the repo to the guest and
# runs this same script there; simulators never boot on the host.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SUITE="${1:?usage: guest-suite.sh ios|messages|ui-iphone|ui-ipad|l10n}"

if [[ -z "${GATE_IN_GUEST:-}" ]]; then
    [ -x "$HOME/.local/bin/gate-in-guest" ] || { echo "no gate-in-guest helper; not running simulators here"; exit 2; }
    cd "$ROOT"
    # The guest has no node: send the runtime for the string check along with the repo.
    if [ "$SUITE" = l10n ]; then
        mkdir -p .gate-tools
        cp "$(command -v node)" .gate-tools/node
    fi
    rc=0
    "$HOME/.local/bin/gate-in-guest" "$0" "$@" || rc=$?
    rm -rf .gate-tools
    exit "$rc"
fi

cd "$ROOT"
if [ "$SUITE" = l10n ]; then
    exec .gate-tools/node scripts/check-xcstrings.mjs --self-test
fi
case "$SUITE" in
    ios)       MODEL="iPhone 17 Pro";         SCHEME=WiseFlyer ;;
    messages)  MODEL="iPhone 17 Pro";         SCHEME=WiseFlyerMessagesTests ;;
    ui-iphone) MODEL="iPhone 17 Pro";         SCHEME=WiseFlyerUITests ;;
    ui-ipad)   MODEL="iPad Pro 13-inch (M5)"; SCHEME=WiseFlyerUITests ;;
    *) echo "unknown suite $SUITE"; exit 2 ;;
esac

# Build output goes on the guest's data disk when it has one.
B="${TMPDIR:-/tmp}/wiseflyer-gate"
[ -d /Volumes/QA/tmp ] && B=/Volumes/QA/tmp/wiseflyer-gate
mkdir -p "$B/tmp"
export TMPDIR="$B/tmp/"

# A fresh simulator of the suite's device type, removed afterwards.
SIM="$(xcrun simctl create "Wise Flyer gate $SUITE" "$MODEL")"
trap 'xcrun simctl shutdown "$SIM" >/dev/null 2>&1; xcrun simctl delete "$SIM" >/dev/null 2>&1' EXIT
xcrun simctl bootstatus "$SIM" -b >/dev/null

LOG="$B/$SUITE.log"
RESULT="$B/$SUITE.xcresult"
rm -rf "$RESULT"
rc=0
# Ad-hoc signed, so the keychain the tests use is real.
xcodebuild test -project WiseFlyer.xcodeproj -scheme "$SCHEME" \
    -destination "platform=iOS Simulator,id=$SIM" \
    -parallel-testing-enabled NO -collect-test-diagnostics never \
    -test-timeouts-enabled YES -maximum-test-execution-time-allowance 900 \
    CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=8ZVSPZYSVF PROVISIONING_PROFILE_SPECIFIER= \
    -derivedDataPath "$B/dd" -resultBundlePath "$RESULT" \
    > "$LOG" 2>&1 || rc=$?

passed=$(grep -cE "^Test [Cc]ase .*' passed" "$LOG" || true)
failed=$(grep -cE "^Test [Cc]ase .*' failed" "$LOG" || true)
# No test may decline to run.
notrun="$(grep -E "^Test Case .*' skipped" "$LOG" | sed -E "s/^Test Case '-\[([^]]*)\].*/\1/" || true)"
unexpected="$notrun"
echo "$SUITE on $MODEL: $passed passed, $failed failed"
grep -E "Test run with [0-9]+ tests" "$LOG" | tail -1 || true
if [ "$rc" -ne 0 ] || [ "$failed" -ne 0 ]; then
    grep -E "error:|^Test [Cc]ase .*' failed|\*\* TEST|✘" "$LOG" | sort -u | head -40 | cut -c1-300
    echo "Executed $((passed + failed)) tests, with $failed failures (xcodebuild exit $rc)"
    exit 1
fi
if [ "$passed" -eq 0 ] || [ -n "$unexpected" ]; then
    echo "FAIL: ${unexpected:-no test ran}"
    exit 1
fi
echo "Executed $passed tests, with 0 failures"
rm -rf "$RESULT"
