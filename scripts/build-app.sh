#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo 'Requiere macOS'; exit 1; }
swift build -c release
BIN="$(swift build -c release --show-bin-path)"
APP="$PWD/dist/DS4Predictive.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/DS4Predictive" "$APP/Contents/MacOS/DS4Predictive"
for resource in "$BIN"/*.bundle; do
  [[ -d "$resource" ]] || continue
  cp -R "$resource" "$APP/Contents/Resources/"
  cp -R "$resource" "$APP/Contents/MacOS/"
done
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DS4Predictive</string>
<key>CFBundleIdentifier</key><string>local.ds4predictive.app</string>
<key>CFBundleName</key><string>DS4Predictive</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>2</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "$APP"
