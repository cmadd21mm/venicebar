#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
export MACOSX_DEPLOYMENT_TARGET=14.0
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
swiftc -parse-as-library Usage.swift Tests.swift -o .build/check
.build/check
app=".build/VeniceBar.app"
mkdir -p "$app/Contents/MacOS"
swiftc -parse-as-library -O Usage.swift App.swift -o "$app/Contents/MacOS/VeniceBar"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>VeniceBar</string>
<key>CFBundleIdentifier</key><string>io.github.cmadd21mm.venicebar</string>
<key>CFBundleExecutable</key><string>VeniceBar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Ready. Run open $app"
