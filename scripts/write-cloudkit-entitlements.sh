#!/bin/bash
set -euo pipefail

output="${1:?Provide an output path}"
container="${2:?Provide a CloudKit container identifier}"
environment="${3:?Provide Development or Production}"
platform="${4:-macos}"

# Container identifiers are interpolated into XML. Accept only valid identifier characters.
if [[ ! "$container" =~ ^iCloud\.[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)*$ ]]; then
    printf 'Invalid CloudKit container identifier.\n' >&2
    exit 2
fi

case "$environment" in
    Development) aps=development ;;
    Production) aps=production ;;
    *) printf 'Use Development or Production for the CloudKit environment.\n' >&2; exit 2 ;;
esac

case "$platform" in
    macos)
        push_key=com.apple.developer.aps-environment
        mac_entitlements='    <key>com.apple.security.app-sandbox</key>
    <true/>
    <key>com.apple.security.network.client</key>
    <true/>'
        ;;
    ios)
        push_key=aps-environment
        mac_entitlements=''
        ;;
    *) printf 'Use macos or ios for the platform.\n' >&2; exit 2 ;;
esac

cat > "$output" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
$mac_entitlements
    <key>com.apple.developer.icloud-container-identifiers</key>
    <array><string>$container</string></array>
    <key>com.apple.developer.icloud-container-environment</key>
    <string>$environment</string>
    <key>com.apple.developer.icloud-services</key>
    <array><string>CloudKit</string></array>
    <key>$push_key</key>
    <string>$aps</string>
</dict>
</plist>
PLIST

plutil -lint "$output" >/dev/null
