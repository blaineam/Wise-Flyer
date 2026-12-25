#!/bin/bash
# Xcode Cloud post-clone for Wise Flyer.
#
# This repo commits its .xcodeproj, so nothing has to be generated here. The only
# job of this script is to stop runs that a docs-only push should never have
# started in the first place.
set -euo pipefail

# Stop at once when this version is already on sale (shared guard, pinned). Goes on if it can't be fetched.
if guard=$(curl -fsSL --max-time 20 https://raw.githubusercontent.com/blaineam/ark/269cfb610acf7041a0ebe5f9124fed78f88bf99e/ci/xcc-version-guard.sh); then
  bash -c "$guard" xcc-version-guard "${CI_PRIMARY_REPOSITORY_PATH:-.}" || exit 1
fi

# ---- docs-only guard ------------------------------------------------------
# Mirrors the workflow's Files-and-Folders start condition in App Store Connect
# (that filter is the real gate; this is belt-and-braces for what it misses).
# If EVERY file changed in this commit is docs / screenshots / store metadata,
# there is nothing to build.
#
# NOTE: exiting non-zero is the ONLY way to stop an Xcode Cloud run early. A run
# that ends with the banner below is a DELIBERATE SKIP, not a broken build.
__REPO="${CI_PRIMARY_REPOSITORY_PATH:-$(pwd)}"
if ( cd "$__REPO" && git rev-parse HEAD~1 >/dev/null 2>&1 ); then
    __CHANGED="$(cd "$__REPO" && git diff --name-only HEAD~1 HEAD || true)"
    __RELEVANT="$(printf '%s\n' "$__CHANGED" | grep -vE '(^|/)(docs|screenshots|appstore|AppStore|Documentation|\.claude)/|\.(md|monkr)$|(^|/)(\.local-ci\.conf|\.local-screenshots\.conf|knox\.config\.mjs|soren\.config\.mjs|changelog\.txt|build\.log)$' || true)"
    if [ -n "$__CHANGED" ] && [ -z "$__RELEVANT" ]; then
        echo "=============================================================="
        echo "  BUILD SKIPPED — this is NOT a failure."
        echo "  Every file in this commit is docs/screenshots/metadata:"
        printf '%s\n' "$__CHANGED" | sed 's/^/    /'
        echo "  Nothing here affects the app binary, so the run stops now"
        echo "  instead of burning compute minutes and uploading a build."
        echo "=============================================================="
        exit 1
    fi
fi
# ---- end docs-only guard --------------------------------------------------
# WiseFlyer.xcodeproj consumes the local path package ../../Tether/swift/TetherKit. On Xcode Cloud that
# resolves to /Volumes/Tether (root-owned, absent). Same approach as Tri-Add: clone the public Tether
# repo next to the checkout (a writable folder), pinned for reproducible builds, then point this CI
# clone's project at it. The committed project is untouched in git. Bump the pin deliberately.
TETHER_REF="aed5599feb1ecf245f0068e6895514286bcea0d4"
__SIBLINGS="$(cd "$__REPO/.." && pwd)"
rm -rf "$__SIBLINGS/Tether"
git clone --quiet https://github.com/blaineam/Tether.git "$__SIBLINGS/Tether"
git -C "$__SIBLINGS/Tether" checkout --quiet "$TETHER_REF"
test -f "$__SIBLINGS/Tether/swift/TetherKit/Package.swift" || { echo "TetherKit missing from Tether@$TETHER_REF"; exit 1; }
sed -i '' 's#\.\./\.\./Tether/swift/TetherKit#../Tether/swift/TetherKit#g' "$__REPO"/*.xcodeproj/project.pbxproj
grep -q 'relativePath = ../Tether/swift/TetherKit' "$__REPO"/*.xcodeproj/project.pbxproj || { echo "project not repointed to TetherKit"; exit 1; }
echo "TetherKit ready at $__SIBLINGS/Tether/swift/TetherKit"

echo "=== Wise Flyer: post-clone complete (build-relevant changes present) ==="
