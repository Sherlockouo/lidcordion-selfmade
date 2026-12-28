#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
APP_DIR=".build/LidcordionSelfMade.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp .build/release/LidcordionSelfMade "$APP_DIR/Contents/MacOS/LidcordionSelfMade"
cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>LidcordionSelfMade</string>
    <key>CFBundleIdentifier</key><string>local.lidcordion.selfmade</string>
    <key>CFBundleName</key><string>Lidcordion Self-Made</string>
    <key>CFBundleDisplayName</key><string>Lidcordion Self-Made</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
# Start a fresh app instance so recording always targets the visible window
# and never reuses a hidden window from a previous run.
open -n "$PWD/$APP_DIR"
