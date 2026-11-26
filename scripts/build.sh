#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

build_dir="$(mktemp -d /tmp/named-timers-build.XXXXXX)"
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/Vratika.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" \
    -Xfrontend -disable-sandbox -module-cache-path "$build_dir/modules" \
    Sources/*.swift -o "$app/Contents/MacOS/NamedTimers"
# Fonts (Google Fonts, SIL Open Font License) ship inside the app with their licences.
cp -R Resources/Fonts "$app/Contents/Resources/Fonts"
swift -module-cache-path "$build_dir/modules" scripts/render-icon.swift "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.namedtimers.app</string>
    <key>CFBundleExecutable</key><string>NamedTimers</string>
    <key>CFBundleName</key><string>Vratika</string>
    <key>CFBundleDisplayName</key><string>Vratika</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>ATSApplicationFontsPath</key><string>Fonts</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
mkdir -p dist
# Replace only the generated bundle after a successful build. The bundle ID stays the same as
# when the app was called Named Timers and Ritual, so saved timers, habits and history carry over.
rm -rf "dist/Vratika.app" "dist/Ritual.app" "dist/Named Timers.app"
mv "$app" dist/
printf 'Built %s/dist/Vratika.app\n' "$PWD"
