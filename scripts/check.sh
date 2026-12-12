#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive App Core/Sources Core/Tests UITests Core/Package.swift
python3 scripts/check_structure.py
python3 scripts/check_ios_test_command.py
swift test --package-path Core "$@"
swift build --configuration release --package-path Core "$@"

sources=()
while IFS= read -r -d '' source; do
  sources+=("$source")
done < <(find App UITests -name '*.swift' -print0)
swiftc -frontend -parse "${sources[@]}"

if [[ "$(uname -s)" == "Darwin" ]]; then
  xcodebuild -project MoneyLog.xcodeproj -scheme MoneyLog \
    -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
fi
