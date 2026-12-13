#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=build/ActonKeeper.app
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
for arch in arm64 x86_64; do
  xcrun swiftc -O -target "$arch-apple-macos13.0" ActonKeeper.swift -o "build/$arch"
done
xcrun lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/ActonKeeper"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto -c -k --keepParent --norsrc "$app" build/ActonKeeper-macOS-universal.zip
