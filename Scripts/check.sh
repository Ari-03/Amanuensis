#!/bin/bash
set -euo pipefail
app_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$app_root"
xcrun swift-format lint --strict --recursive Amanuensis Tests Packages/LocalSpeech/Sources Packages/LocalSpeech/Tests
swift test
checks_dir="$(mktemp -d "${TMPDIR:-/tmp}/amanuensis-checks.XXXXXX")"
trap 'rm -rf "$checks_dir"' EXIT
xcrun swiftc -swift-version 6 Amanuensis/Core/Domain.swift \
    Amanuensis/Storage/LocalStore.swift Tests/Storage/LocalStoreChecks.swift \
    -o "$checks_dir/storage-checks"
"$checks_dir/storage-checks"
if [[ -x Scripts/check-network.sh ]]; then Scripts/check-network.sh; fi
Scripts/check-app-model.sh
Scripts/check-shortcuts.sh
Scripts/check-playback.sh
Scripts/check-delivery.sh
Scripts/check-helper-isolation.sh
Scripts/check-s1-runner.sh
Scripts/check-release-version.sh
Scripts/check-release-signing.sh
Scripts/check-update-signing.sh
Scripts/check-release-publication.sh
git diff --check
