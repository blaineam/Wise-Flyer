#!/usr/bin/env bash
# Wise Flyer App Store screenshots (iPhone).
# Uses the app's gated ScreenshotMode flow: launch with
#   -WiseFlyerScreenshotScene <welcome|gameover|attack>
# to land on a deterministic, PII-free demo scene (owl flyer + night sky + city,
# a sample game-over with a gold medal, and the Attack menu). No real player data
# or Game Center calls. Frame with docs/appstore-screenshots/WiseFlyer-iphone.monkr.
#
# NOTE: the project had conflict-copy duplicate files ("X 2.swift") that broke the
# build with "invalid redeclaration"; remove any "* 2.swift" files before building.
set -uo pipefail
cd "$(dirname "$0")/.."
BUNDLE=com.cenode.TechyOwlFlyer
IPHONE="${IPHONE_SIM:-iPhone 17 Pro Max}"
DD=.build-ios-shots

# Guard: bail if conflict-copy dupes are present (they break the build).
if find "Wise Flyer/Shared" -name "* 2.swift" 2>/dev/null | grep -q .; then
  echo "✗ Remove conflict-copy '* 2.swift' files first (they cause invalid-redeclaration build errors)."; exit 1
fi

echo "• Building…"
xcodebuild -project "Wise Flyer/WiseFlyer.xcodeproj" -scheme WiseFlyer \
  -destination "generic/platform=iOS Simulator" -configuration Debug \
  -derivedDataPath "$DD" -allowProvisioningUpdates CODE_SIGNING_ALLOWED=NO build >/dev/null
APP=$(ls -d "$DD/Build/Products/Debug-iphonesimulator/"*.app | grep -vi message | head -1)

udid=$(xcrun simctl list devices available | grep -F "$IPHONE (" | head -1 | grep -oE '[0-9A-F-]{36}')
xcrun simctl boot "$udid" 2>/dev/null; xcrun simctl bootstatus "$udid" -b >/dev/null 2>&1
xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null
xcrun simctl install "$udid" "$APP"
mkdir -p docs/appstore-screenshots/iphone/raw

# scene -> output name (ScreenshotMode demo scenes)
shoot() {  # $1=scene $2=outfile
  xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null; sleep 1
  xcrun simctl launch "$udid" "$BUNDLE" -WiseFlyerScreenshotScene "$1" >/dev/null 2>&1
  sleep 7
  xcrun simctl io "$udid" screenshot "docs/appstore-screenshots/iphone/raw/$2.png" 2>/dev/null && echo "  ✓ $2"
}
shoot welcome  01-prepare
shoot gameover 02-gameover
shoot attack   03-attack
echo "• Frame: monkr render docs/appstore-screenshots/WiseFlyer-iphone.monkr --screenshots <raw/*> --out <dir> --save"
