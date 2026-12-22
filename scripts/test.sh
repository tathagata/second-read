#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

DESTINATION="${SECOND_READ_TEST_DESTINATION:-platform=iOS Simulator,name=iPhone 15,OS=latest}"

xcodebuild \
  -project SecondRead.xcodeproj \
  -scheme SecondRead \
  -destination "$DESTINATION" \
  -derivedDataPath .build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  test
