#!/bin/zsh
# Builds dist/Exhale.app from the SwiftPM executable.
#
# Usage: scripts/build-app.sh [debug|release]   (default: release)
#
# Works with only the Command Line Tools installed. The bundle is ad-hoc
# signed for local runs; Developer ID signing, notarization and a universal
# (arm64 + x86_64) build need full Xcode and are not done here.
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-release}"
swift build -c "$configuration" --product Exhale
binary="$(swift build -c "$configuration" --show-bin-path)/Exhale"

app="dist/Exhale.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Exhale"
cp Support/Info.plist "$app/Contents/Info.plist"
printf 'APPL????' > "$app/Contents/PkgInfo"

codesign --force --sign - --timestamp=none "$app"
echo "Built $app ($configuration, $(uname -m), ad-hoc signed)"
