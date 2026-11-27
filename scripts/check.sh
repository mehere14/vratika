#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
check_dir="$(mktemp -d)"
trap 'rm -rf "$check_dir"' EXIT
swiftc -swift-version 5 -Xfrontend -disable-sandbox -module-cache-path "$check_dir/modules" \
    Sources/TimerSequence.swift Sources/Activity.swift Sources/TimerLibrary.swift Sources/TimerStore.swift Tests/TimerChecks.swift -o "$check_dir/check"
"$check_dir/check" "$check_dir"
