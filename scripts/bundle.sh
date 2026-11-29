#!/bin/sh
# Builds dist/UsageHUD.app (release, ad-hoc signed).
set -eu
cd "$(dirname "$0")/../app"
swift build -c release --product UsageHUD
BIN="$(swift build -c release --show-bin-path)/UsageHUD"
APP=../dist/UsageHUD.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/UsageHUD"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.usagehud</string>
  <key>CFBundleName</key><string>Usage HUD</string>
  <key>CFBundleExecutable</key><string>UsageHUD</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.3</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $(cd "$(dirname "$APP")" && pwd)/UsageHUD.app"
