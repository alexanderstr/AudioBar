#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Stage outside synced folders, which can attach Finder metadata that breaks signing.
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/audiobar-build.XXXXXX")"
trap 'rm -rf "$STAGING_DIR"' EXIT
APP="$STAGING_DIR/AudioBar.app"
mkdir -p "$APP/Contents/MacOS" build/ModuleCache
cp -X Resources/Info.plist "$APP/Contents/Info.plist"
xcrun swiftc Sources/main.swift Sources/MeterDSP.swift Sources/SpectrumDSP.swift Sources/SpectrumPanel.swift \
  -target "$(uname -m)-apple-macosx13.0" -module-cache-path build/ModuleCache \
  -framework Cocoa -framework ScreenCaptureKit -framework CoreMedia -framework Accelerate \
  -O -swift-version 5 -o "$APP/Contents/MacOS/AudioBar"
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
ditto --noextattr "$APP" build/AudioBar.app
xattr -cr build/AudioBar.app
codesign --verify --deep --strict build/AudioBar.app
echo "Built build/AudioBar.app"
