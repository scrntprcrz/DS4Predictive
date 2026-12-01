#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output="$(mktemp -d)"
trap 'rm -rf "$output"' EXIT
src=Sources/DS4Predictive/OriginalTrackpad
swiftc "$src/TouchReport.swift" OriginalTests/main.swift -o "$output/test-parser"
"$output/test-parser"
swiftc "$src/TouchReport.swift" "$src/TouchpadController.swift" "$src/PointerMotion.swift" "$src/GestureFeedback.swift" OriginalTests/Gestures/Fakes.swift OriginalTests/Gestures/main.swift -o "$output/test-gestures"
"$output/test-gestures"
swiftc "$src/PointerMotion.swift" "$src/GestureFeedback.swift" OriginalTests/Motion/main.swift -o "$output/test-motion"
"$output/test-motion"
