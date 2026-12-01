#!/bin/bash
set -euo pipefail
# Runs the real AppModel with stand-ins for capture, speech, cleanup, delivery and the other system
# services (Tests/App/AppModelFakes.swift), and a stand-in LocalSpeech module so MLX is not needed.
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
check_directory="$(mktemp -d "${TMPDIR:-/tmp}/amanuensis-app-model-checks.XXXXXX")"
trap 'rm -rf "$check_directory"' EXIT
xcrun swiftc -swift-version 6 -parse-as-library -emit-library -emit-module -module-name LocalSpeech -target arm64-apple-macos26.0 \
    "$repo_root/Tests/App/FakeLocalSpeech.swift" -o "$check_directory/libLocalSpeech.dylib" \
    -emit-module-path "$check_directory/LocalSpeech.swiftmodule"
xcrun swiftc -swift-version 6 -parse-as-library -target arm64-apple-macos26.0 \
    -I "$check_directory" -L "$check_directory" -lLocalSpeech -Xlinker -rpath -Xlinker "$check_directory" \
    "$repo_root"/Amanuensis/Core/*.swift \
    "$repo_root/Amanuensis/Storage/LocalStore.swift" \
    "$repo_root/Amanuensis/Inference/SpeechEngine.swift" \
    "$repo_root/Amanuensis/App/AppModel.swift" \
    "$repo_root/Tests/App/AppModelFakes.swift" \
    "$repo_root/Tests/App/AppModelChecks.swift" \
    -lsqlite3 -o "$check_directory/app-model-checks"
AMANUENSIS_MODEL_CATALOG="$repo_root/Amanuensis/Models/ModelCatalog.json" "$check_directory/app-model-checks"
