#!/bin/zsh
# Runs the Swift Testing suites.
#
# With full Xcode installed, `swift test` works as-is. With only the Command
# Line Tools, Swift Testing lives in a framework folder SwiftPM doesn't search
# by default, so this script adds it.
set -euo pipefail
cd "$(dirname "$0")/.."

extra=()
developer_dir="$(xcode-select -p)"
if [[ "$developer_dir" == *CommandLineTools* ]]; then
  frameworks="$developer_dir/Library/Developer/Frameworks"
  libs="$developer_dir/Library/Developer/usr/lib"
  # The CLT copy of _Testing_Foundation.framework ships without module files,
  # so the Testing+Foundation cross-import overlay can't load. Exhale's tests
  # don't use it, so overlays are disabled.
  extra=(
    -Xswiftc -Xfrontend -Xswiftc -disable-cross-import-overlays
    -Xswiftc -F -Xswiftc "$frameworks"
    -Xlinker -F -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$frameworks"
    -Xlinker -rpath -Xlinker "$libs"
  )
fi

swift test "${extra[@]}" "$@"
