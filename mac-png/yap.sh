#!/bin/bash
# PNG Yap'ı derler, ikon ekler, imzalar ve zipler (macOS'ta çalışır).
set -euo pipefail
cd "$(dirname "$0")"
OUT=build
APP="$OUT/PNG Yap.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for a in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$a-apple-macos12.0" Kaynak/main.swift -o "$OUT/PNGYap-$a"
done
lipo -create "$OUT/PNGYap-arm64" "$OUT/PNGYap-x86_64" -output "$APP/Contents/MacOS/PNGYap"
cp Kaynak/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
IS="$OUT/AppIcon.iconset"; mkdir -p "$IS"
for s in 16 32 128 256 512; do
  sips -z $s $s Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$IS" -o "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
(cd "$OUT" && ditto -c -k --keepParent "PNG Yap.app" "PNG-Yap.zip")
echo "Hazır: $OUT/PNG-Yap.zip"
