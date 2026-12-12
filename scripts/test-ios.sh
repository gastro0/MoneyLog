#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

simulator_id="$(python3 scripts/select_simulator.py)"
xcrun simctl bootstatus "$simulator_id" -b
mkdir -p TestResults
xcodebuild -project MoneyLog.xcodeproj -scheme MoneyLog \
  -destination "platform=iOS Simulator,id=$simulator_id" \
  -destination-timeout 120 \
  -parallel-testing-enabled NO \
  -resultBundlePath "TestResults/UI-$(date +%Y%m%d-%H%M%S).xcresult" \
  ARCHS="$(uname -m)" ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO test
