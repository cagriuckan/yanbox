#!/bin/bash
# Builds dist/Yanbox.app for this Mac, signed ad hoc.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Yanbox
app=dist/Yanbox.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Sources/Yanbox/Logos "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/Yanbox" "$app/Contents/MacOS/Yanbox"
cat > "$app/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.yanbox.Yanbox</string>
<key>CFBundleName</key><string>Yanbox</string>
<key>CFBundleExecutable</key><string>Yanbox</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>tr</string></array>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "Built $app"
