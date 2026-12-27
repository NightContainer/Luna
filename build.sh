#!/usr/bin/env bash
# VERSION replaces the version in Info.plist
set -euo pipefail
cd "$(dirname "$0")"

TARGET=arm64-apple-ios15.0
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
FRAMEWORK=out/Luna.framework

rm -rf out
mkdir -p "$FRAMEWORK"

xcrun clang -target "$TARGET" -isysroot "$SDK" -Os -Wall -std=gnu17 -fobjc-arc -fmodules \
  -c Sources/LunaMain.m -o out/LunaMain.o

xcrun swiftc -target "$TARGET" -sdk "$SDK" -O -whole-module-optimization -swift-version 5 \
  -parse-as-library -module-name Luna -import-objc-header Sources/Luna-Bridging-Header.h \
  -emit-library -o "$FRAMEWORK/Luna" Sources/*.swift out/LunaMain.o \
  -Xlinker -install_name -Xlinker @rpath/Luna.framework/Luna \
  -Xlinker -dead_strip -Xlinker -x -Xlinker -adhoc_codesign

cp Info.plist Icon.png Placeholder.png "$FRAMEWORK/"
if [ -n "${VERSION:-}" ]; then
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$FRAMEWORK/Info.plist"
  plutil -replace CFBundleVersion -string "$VERSION" "$FRAMEWORK/Info.plist"
fi

(cd out && zip -qrX Luna.framework.zip Luna.framework)
echo "out/Luna.framework.zip"
