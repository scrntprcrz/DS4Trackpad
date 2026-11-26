#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
output="$(mktemp -d)"
trap 'rm -rf "$output"' EXIT
swiftc DS4Trackpad/TouchReport.swift Tests/main.swift -o "$output/test-parser"
"$output/test-parser"
swiftc DS4Trackpad/TouchReport.swift DS4Trackpad/TouchpadController.swift DS4Trackpad/PointerMotion.swift DS4Trackpad/GestureFeedback.swift Tests/Gestures/Fakes.swift Tests/Gestures/main.swift -o "$output/test-gestures"
"$output/test-gestures"

swiftc DS4Trackpad/PointerMotion.swift DS4Trackpad/GestureFeedback.swift Tests/Motion/main.swift -o "$output/test-motion"
"$output/test-motion"
