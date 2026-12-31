#!/bin/bash
# Builds "build/Photo Sweep.app". Needs a Mac with Xcode or its command line tools.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product PhotoSweep
app="build/Photo Sweep.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/PhotoSweep" "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"
cp -R Support/AppIcon.icns Support/en.lproj Support/de.lproj "$app/Contents/Resources/"
# Releases are signed with a certificate, so that the Photos permission stays after an update.
# Without one ("-") the app is only good for this Mac, and macOS may ask again after each build.
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
echo "Built $app"
