#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

xcodebuild \
  -project SecondRead.xcodeproj \
  -scheme SecondRead \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath .build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  build
