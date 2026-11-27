#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

build_dir="$(mktemp -d /tmp/named-timers-build.XXXXXX)"
trap 'rm -rf "$build_dir"' EXIT
app="$build_dir/Vratika.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

mode="${1:-}"
legacy_bundle_id="local.namedtimers.app"
bundle_id="$legacy_bundle_id"
case "$mode" in
    '') architectures=("$(uname -m)") ;;
    --sandbox | --app-store)
        architectures=(arm64 x86_64)
        bundle_id="${VRATIKA_STORE_BUNDLE_ID:-$legacy_bundle_id}"
        ;;
    *) printf 'Usage: %s [--sandbox | --app-store]\n' "$0" >&2; exit 2 ;;
esac

if [[ "$mode" == --app-store ]]; then
    : "${VRATIKA_STORE_APP_SIGNING_IDENTITY:?Set the Apple Distribution signing identity}"
    : "${VRATIKA_STORE_INSTALLER_SIGNING_IDENTITY:?Set the Mac Installer Distribution signing identity}"
    : "${VRATIKA_STORE_PROFILE:?Set the path to the Mac App Store Connect provisioning profile}"
    : "${VRATIKA_ICLOUD_CONTAINER_ID:?Set the CloudKit container identifier}"
fi

binaries=()
for architecture in "${architectures[@]}"; do
    binary="$build_dir/NamedTimers-$architecture"
    swiftc -O -swift-version 5 -target "$architecture-apple-macosx14.0" \
        -Xfrontend -disable-sandbox -module-cache-path "$build_dir/modules" \
        Sources/*.swift -o "$binary"
    binaries+=("$binary")
done
if [[ -z "$mode" ]]; then
    mv "${binaries[0]}" "$app/Contents/MacOS/NamedTimers"
else
    lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/NamedTimers"
fi
# Fonts (Google Fonts, SIL Open Font License) ship inside the app with their licences.
cp -R Resources/Fonts "$app/Contents/Resources/Fonts"
cp Resources/PrivacyInfo.xcprivacy "$app/Contents/Resources/"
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
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHumanReadableCopyright</key><string>Copyright © 2026 CoralWorks Innovations Inc.</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>ATSApplicationFontsPath</key><string>Fonts</string>
</dict>
</plist>
PLIST
plutil -replace CFBundleIdentifier -string "$bundle_id" "$app/Contents/Info.plist"

identity=-
signing_options=()
if [[ -n "$mode" ]]; then
    entitlements="$build_dir/AppStore.entitlements"
    cp Resources/AppStore.entitlements "$entitlements"
    cp Resources/container-migration.plist "$app/Contents/Resources/"
    signing_options=(--entitlements "$entitlements")
fi

if [[ "$mode" == --app-store ]]; then
    identity="$VRATIKA_STORE_APP_SIGNING_IDENTITY"
    profile="$build_dir/profile.plist"
    security cms -D -i "$VRATIKA_STORE_PROFILE" -o "$profile"
    app_id=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$profile")
    team_id=$(plutil -extract TeamIdentifier.0 raw "$profile")
    if [[ "${app_id#*.}" != "$bundle_id" ]]; then
        printf 'The provisioning profile does not match bundle ID %s.\n' "$bundle_id" >&2
        exit 2
    fi
    container="$VRATIKA_ICLOUD_CONTAINER_ID"
    profile_containers=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.icloud-container-identifiers' "$profile" 2>/dev/null || true)
    profile_services=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.icloud-services' "$profile" 2>/dev/null || true)
    aps_environment=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.aps-environment' "$profile" 2>/dev/null || true)
    if ! grep -Fqx "    $container" <<<"$profile_containers" ||
       { [[ "$profile_services" != '*' ]] && ! grep -Fqx "    CloudKit" <<<"$profile_services"; } ||
       [[ "$aps_environment" != production ]]; then
        printf 'Use a Mac App Store provisioning profile with CloudKit container %s and production push notifications enabled.\n' "$container" >&2
        exit 2
    fi
    ./scripts/write-cloudkit-entitlements.sh "$entitlements" "$container" Production
    plutil -replace CFBundleVersion -string "${VRATIKA_STORE_BUILD_NUMBER:-2}" "$app/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $app_id" "$entitlements"
    /usr/libexec/PlistBuddy -c "Add :com.apple.developer.team-identifier string $team_id" "$entitlements"
    cp "$VRATIKA_STORE_PROFILE" "$app/Contents/embedded.provisionprofile"
fi

if [[ -n "$mode" ]]; then
    codesign --force --sign "$identity" "${signing_options[@]}" "$app"
else
    codesign --force --sign "$identity" "$app"
fi
codesign --verify --strict "$app"

mkdir -p dist
if [[ "$mode" == --app-store ]]; then
    productbuild --sign "$VRATIKA_STORE_INSTALLER_SIGNING_IDENTITY" \
        --component "$app" /Applications "$build_dir/Vratika.pkg"
    mv "$build_dir/Vratika.pkg" dist/
    printf 'Built %s/dist/Vratika.pkg\n' "$PWD"
    exit
fi
if [[ "$mode" == --sandbox ]]; then
    mkdir -p dist/sandbox
    rm -rf dist/sandbox/Vratika.app
    mv "$app" dist/sandbox/
    printf 'Built %s/dist/sandbox/Vratika.app\n' "$PWD"
    exit
fi
# Replace only the generated bundle after a successful build. The bundle ID stays the same as
# when the app was called Named Timers and Ritual, so saved timers, habits and history carry over.
rm -rf "dist/Vratika.app" "dist/Ritual.app" "dist/Named Timers.app"
mv "$app" dist/
printf 'Built %s/dist/Vratika.app\n' "$PWD"
