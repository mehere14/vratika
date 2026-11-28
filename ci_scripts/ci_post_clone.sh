#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
team_id="${VRATIKA_DEVELOPMENT_TEAM:-${CI_TEAM_ID:-}}"
container="${VRATIKA_ICLOUD_CONTAINER_ID:-}"
signing=Resources/GeneratedSigning

if [[ "${CI_XCODEBUILD_ACTION:-}" == archive && -z "$container" ]]; then
    printf 'Set VRATIKA_ICLOUD_CONTAINER_ID in the release workflow before archiving.\n' >&2
    exit 2
fi
if [[ ! "$team_id" =~ ^[A-Z0-9]{10}$ ]]; then
    printf 'Set VRATIKA_DEVELOPMENT_TEAM for local signing or use the Xcode Cloud CI_TEAM_ID.\n' >&2
    exit 2
fi

mkdir -p "$signing"
if [[ -n "$container" ]]; then
    ./scripts/write-cloudkit-entitlements.sh "$signing/CloudKit.entitlements" "$container" Development
    ./scripts/write-cloudkit-entitlements.sh "$signing/iOS-CloudKit.entitlements" "$container" Development ios
fi

{
    printf 'CODE_SIGN_STYLE = Automatic\n'
    printf 'CODE_SIGN_IDENTITY = Apple Development\n'
    printf 'DEVELOPMENT_TEAM = %s\n' "$team_id"
    if [[ -n "$container" ]]; then
        printf 'CODE_SIGN_ENTITLEMENTS = Resources/GeneratedSigning/CloudKit.entitlements\n'
        printf 'VRATIKA_IOS_ENTITLEMENTS = Resources/GeneratedSigning/iOS-CloudKit.entitlements\n'
    fi
} > "$signing/Signing.xcconfig"
