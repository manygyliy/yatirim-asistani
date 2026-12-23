#!/bin/bash
# Damla'yı evrensel (Apple Silicon + Intel) derler, imzalar ve zipler (macOS'ta çalışır).
set -euo pipefail
cd "$(dirname "$0")"
OUT=build
APP="$OUT/Damla.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
sw_vers; xcodebuild -version || true
for a in arm64 x86_64; do
  xcrun swiftc -O -swift-version 5 -parse-as-library -module-name Damla -target "$a-apple-macos14.0" \
    Kaynak/*.swift -o "$OUT/Damla-$a"
done
lipo -create "$OUT/Damla-arm64" "$OUT/Damla-x86_64" -output "$APP/Contents/MacOS/Damla"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
cp Nasil-acilir.txt "$OUT/"
(cd "$OUT" && ditto -c -k --sequesterRsrc --keepParent "Damla.app" "Damla.zip")
echo "Hazır: $OUT/Damla.zip"
