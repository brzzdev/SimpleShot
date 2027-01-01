#!/bin/zsh
# Builds the prototype and opens it. BUILD_ONLY=1 stops after building.
set -e
cd "${0:A:h}"
app="build/SimpleShot Recording Prototype.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
xcrun swiftc -O -swift-version 6 -default-isolation MainActor -target arm64-apple-macosx27.0 \
  -o build/prototype ./*.swift
install build/prototype "$app/Contents/MacOS/prototype"
# A real identity keeps the Screen Recording permission between builds.
identity="${IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/ {print $2; exit}')}"
codesign --force --sign "${identity:--}" --entitlements Prototype.entitlements "$app"
[[ -n "$BUILD_ONLY" ]] && exit 0
pkill -f "SimpleShot Recording Prototype.app" || true
open "$app"
