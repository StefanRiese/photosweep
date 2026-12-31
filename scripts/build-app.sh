#!/bin/bash
# Builds "build/Photo Sweep.app". Needs a Mac with Xcode or its command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product PhotoSweep
app="build/Photo Sweep.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/PhotoSweep" "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"
# Signed for this Mac only. macOS needs a signature to remember the Photos permission.
codesign --force --sign - "$app"
echo "Built $app"
