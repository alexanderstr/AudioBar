#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/ModuleCache build/Tests
xcrun swiftc Sources/MeterDSP.swift Tests/Meter/main.swift -module-cache-path build/ModuleCache -o build/Tests/meter
build/Tests/meter
xcrun swiftc Sources/SpectrumDSP.swift Tests/Spectrum/main.swift -module-cache-path build/ModuleCache -framework Accelerate -o build/Tests/spectrum
build/Tests/spectrum
