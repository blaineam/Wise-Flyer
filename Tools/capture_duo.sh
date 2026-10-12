#!/usr/bin/env bash
#
# Captures Wise Flyer on the iPhone Duo: the COVER panel (1398x2034) and the INNER panel
# (landscape when unfolded) — App Store slot APP_IPHONE_DUO. Mirrors Tools/capture_screenshots.sh's
# iPhone leg (same -WiseFlyerScreenshotScene routes, same scenes).
#
# PRECONDITION: two booted iPhone Duo simulators, one folded (cover live) and one unfolded (inner
# live). The fold cannot be scripted; this script never boots, reboots or shuts a Duo sim down.
# See _shared/screenshots/capture-lib.sh (cap_duo_*).
#
# Output: screenshots/iphone-duo-cover/ and screenshots/iphone-duo-inner/ (+ <locale>/ when
# CAP_LOCALES is set; locales ride launch arguments only — no system-language reboot).
# Each scene is captured only on the panel DUO_PLAN (.local-screenshots.conf) assigns it.
# Usage: ./Tools/capture_duo.sh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# shellcheck disable=SC1091
source "$PROJECT_ROOT/../../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.cenode.TechyOwlFlyer"
ROUTE_FLAG="WiseFlyerScreenshotScene"
SETTLE=6
export CAP_APP_NAME="Wise Flyer"
export CAP_STATUSBAR_STRIP=0.03
OUT_DIR="$PROJECT_ROOT/screenshots"

# The panel each scene is captured on (mirrors DUO_PLAN in .local-screenshots.conf).
PLAN_01=cover; PLAN_02=inner; PLAN_03=cover; PLAN_04=inner

cap_duo_prepare "WiseFlyer.xcodeproj" "WiseFlyer" "$BUNDLE_ID" "$HOME/Library/Developer/Xcode/DerivedData/wiseflyer-shots-duo"

for POSTURE in cover inner; do
    UDID="$(cap_duo_udid "$POSTURE")"
    OUT="$OUT_DIR/iphone-duo-$POSTURE"
    # Don't wipe existing locale dirs when CAP_SKIP_CLEAN is set.
    if [ -z "${CAP_SKIP_CLEAN:-}" ]; then rm -rf "$OUT"; fi
    mkdir -p "$OUT"
    echo "==> Duo $POSTURE ($UDID)"

    # scene <plan-key> <route> <file> [settle]
    scene() {
        local key="$1" route="$2" file="$3" settle="${4:-$SETTLE}" plan
        eval "plan=\$PLAN_$key"
        [ "$plan" = "$POSTURE" ] || return 0
        cap_terminate_foreign "$UDID" "$BUNDLE_ID"
        cap_launch "$UDID" "$BUNDLE_ID" "$route" "$ROUTE_FLAG"
        cap_duo_shot "$POSTURE" "$SCENE_OUT/$file.png" "$settle"
    }
    capture_scenes() {
        mkdir -p "$SCENE_OUT"
        scene 01 welcome  01-prepare            # brand hero (owl + night sky + city)
        scene 02 gameplay 02-gameplay           # staged pipes, owl in the gap
        scene 03 attack   03-attack 8           # Attack menu sheet → longer settle
        scene 04 gameover 04-gameover           # gold medal (42 / best 99)
    }

    export CAP_EXTRA_LAUNCH_ARGS=""
    SCENE_OUT="$OUT"
    capture_scenes

    # Localized sets (CAP_LOCALES=big8 or a space list) -> <rawKey>/<locale>/. Launch arguments
    # only: a system-language change needs a sim reboot, which would drop the unfolded posture.
    for LOCALE in $(cap_locales); do
        echo "  — locale $LOCALE"
        export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
        SCENE_OUT="$OUT/$LOCALE"
        capture_scenes
    done
    unset CAP_EXTRA_LAUNCH_ARGS
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" >/dev/null 2>&1 || true
done
echo "✓ Duo captures: $OUT_DIR/iphone-duo-{cover,inner}"
