#!/usr/bin/env bash
#
# Wise Flyer App Store screenshots (iPhone + iPad).
#
# Uses the app's gated ScreenshotMode flow: launching with
#   -WiseFlyerScreenshotScene <welcome|gameplay|attack|gameover>
# lands on a deterministic, PII-free demo scene — no real Game Center
# accounts or player data (Attack shows seeded fictional opponents, and
# Game Center auth is skipped entirely while the flag is present).
#
# Scene lineup mirrors the live App Store listing:
#   iPhone (4): 01 prepare/welcome, 02 gameplay, 03 attack (replaces the
#               retired UIKit "Rankings" scene), 04 game-over
#   iPad   (3): 01 prepare/welcome, 02 gameplay, 03 game-over
#
# Output: screenshots/<device-key>/NN-name.png at native simulator
# resolution. Framing + ASC upload happen in the shared
# update-screenshots.sh pipeline (.local-screenshots.conf +
# docs/appstore-screenshots/*.monkr drive it).
#
# Usage: ./Tools/capture_screenshots.sh

set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

# shellcheck disable=SC1091
source "$PROJECT_ROOT/../../_shared/screenshots/capture-lib.sh"

BUNDLE_ID="com.cenode.TechyOwlFlyer"
# Gameplay particles at the top edge OCR as stray dots; narrow the band.
export CAP_APP_NAME="Wise Flyer"
export CAP_STATUSBAR_STRIP=0.03

SCHEME="WiseFlyer"
PROJECT="WiseFlyer.xcodeproj"
ROUTE_FLAG="WiseFlyerScreenshotScene"
SETTLE=6   # SpriteKit scene + SwiftUI overlays need a few seconds to settle

DEVICES=(
    "iPhone 17 Pro Max:iphone-6.9"
    "iPad Pro 13-inch (M4):ipad-13"
)

OUT_DIR="$PROJECT_ROOT/screenshots"

for entry in "${DEVICES[@]}"; do
    DEVICE_NAME="${entry%%:*}"
    OUTPUT_KEY="${entry##*:}"
    DEVICE_OUT="$OUT_DIR/$OUTPUT_KEY"
    rm -rf "$DEVICE_OUT"   # clear only this device's captures, not siblings

    echo ""
    echo "==> $DEVICE_NAME"
    UDID="$(cap_resolve_udid "$DEVICE_NAME")"
    echo "  UDID: $UDID"
    cap_boot "$UDID"
    cap_clean_statusbar "$UDID"

    echo "  Building…"
    cap_build_install "$UDID" "$PROJECT" "$SCHEME" "$BUNDLE_ID" \
        "/tmp/wiseflyer-shots-dd-$OUTPUT_KEY"

    launch() { cap_launch "$UDID" "$BUNDLE_ID" "$1" "$ROUTE_FLAG"; }
    shot()   { cap_screenshot "$UDID" "$SCENE_OUT/$1.png" "$SETTLE"; }

    # Full store scene set, replayable per locale (extra launch args ride
    # via CAP_EXTRA_LAUNCH_ARGS in cap_launch; SCENE_OUT is the output dir).
    capture_scenes() {
    # 1. Welcome / "Prepare!" — brand hero (owl + night sky + city)
    launch welcome;  shot 01-prepare

    # 2. Mid-flight gameplay (deterministic staged pipes, owl in the gap)
    launch gameplay; shot 02-gameplay

    if [ "$OUTPUT_KEY" = "iphone-6.9" ]; then
        # 3. Attack mode menu (iPhone listing has 4 scenes; this replaces
        #    the retired "Rankings" scene). Sheet animation → longer settle.
        launch attack;   cap_screenshot "$UDID" "$SCENE_OUT/03-attack.png" 8
        # 4. Game over with a gold medal (score 42 / best 99)
        launch gameover; shot 04-gameover
    else
        # 3. Game over with a gold medal (iPad listing has 3 scenes)
        launch gameover; shot 03-gameover
    fi
    }

    SCENE_OUT="$DEVICE_OUT"
    capture_scenes

    # Localized store sets (CAP_LOCALES=big8): the FULL scene list per listing
    # locale into <rawKey>/<locale>/ on every device leg — these become each
    # locale's App Store screenshots after framing.
    if [ -n "$(cap_locales)" ]; then
        for LOCALE in $(cap_locales); do
            echo "  — locale $LOCALE"
            export CAP_EXTRA_LAUNCH_ARGS="$(cap_locale_args "$LOCALE")"
            SCENE_OUT="$DEVICE_OUT/$LOCALE"
            mkdir -p "$SCENE_OUT"
            capture_scenes
        done
        unset CAP_EXTRA_LAUNCH_ARGS
        SCENE_OUT="$DEVICE_OUT"
    fi

    cap_teardown "$UDID" "$BUNDLE_ID"
done

echo ""
echo "==> Done. Raw screenshots in: $OUT_DIR"
ls -la "$OUT_DIR"/*/ 2>/dev/null || true
