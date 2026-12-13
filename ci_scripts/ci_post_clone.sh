#!/bin/bash
# Xcode Cloud post-clone for Wise Flyer.
#
# This repo commits its .xcodeproj, so nothing has to be generated here. The only
# job of this script is to stop runs that a docs-only push should never have
# started in the first place.
set -euo pipefail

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
# WiseFlyer.xcodeproj consumes the local path package ../../Tether/swift/TetherKit. On Xcode Cloud the
# checkout is /Volumes/workspace/repository, so that resolves to /Volumes/Tether, which a clean clone
# does not have. Fetch the public Tether repo there, pinned for reproducible builds. Bump the pin
# deliberately when Wise Flyer needs a newer TetherKit.
TETHER_REF="aed5599feb1ecf245f0068e6895514286bcea0d4"
__TETHER_DIR="$(cd "$__REPO/../.." && pwd)/Tether"
if ! mkdir -p "$__TETHER_DIR" 2>/dev/null; then
    sudo mkdir -p "$__TETHER_DIR" && sudo chown "$(id -un)" "$__TETHER_DIR"
fi
rm -rf "$__TETHER_DIR"/.[!.]* "$__TETHER_DIR"/* 2>/dev/null || true
git clone --quiet https://github.com/blaineam/Tether.git "$__TETHER_DIR"
git -C "$__TETHER_DIR" checkout --quiet "$TETHER_REF"
test -f "$__TETHER_DIR/swift/TetherKit/Package.swift" || { echo "TetherKit missing from Tether@$TETHER_REF"; exit 1; }
echo "TetherKit ready at $__TETHER_DIR/swift/TetherKit"

echo "=== Wise Flyer: post-clone complete (build-relevant changes present) ==="
