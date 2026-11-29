#!/bin/sh
# Selects the newest release (not beta) Xcode installed on a GitHub macOS runner, and prints what it is.
set -eu
latest=$(ls -d /Applications/Xcode_*.app 2>/dev/null | grep -v -i -E 'beta|rc' | sort -V | tail -n 1 || true)
if [ -n "$latest" ]; then sudo xcode-select --switch "$latest"; fi
xcodebuild -version
