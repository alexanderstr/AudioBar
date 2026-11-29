#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="build/AudioBar.app"
mkdir -p "$APP/Contents/MacOS" build/ModuleCache
cp Resources/Info.plist "$APP/Contents/Info.plist"
xcrun swiftc Sources/main.swift Sources/MeterDSP.swift Sources/SpectrumDSP.swift Sources/SpectrumPanel.swift \
  -target "$(uname -m)-apple-macosx13.0" -module-cache-path build/ModuleCache \
  -framework Cocoa -framework ScreenCaptureKit -framework CoreMedia -framework Accelerate \
  -O -swift-version 5 -o "$APP/Contents/MacOS/AudioBar"
xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Built $APP"
