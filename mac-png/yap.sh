#!/bin/bash
# PNG Yap'ı derler, ikon ekler, imzalar ve zipler (macOS'ta çalışır).
set -euo pipefail
cd "$(dirname "$0")"
OUT=build
APP="$OUT/PNG Yap.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
sw_vers; xcodebuild -version | head -1
for a in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$a-apple-macos12.0" Kaynak/main.swift Kaynak/PSDOkuyucu.swift -o "$OUT/PNGYap-$a"
done
lipo -create "$OUT/PNGYap-arm64" "$OUT/PNGYap-x86_64" -output "$APP/Contents/MacOS/PNGYap"
cp Kaynak/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Eski macOS için .icns (yuvarlak köşeli tasarım)
IS="$OUT/AppIcon.iconset"; mkdir -p "$IS"
for s in 16 32 128 256 512; do
  sips -z $s $s Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$IS" -o "$APP/Contents/Resources/AppIcon.icns"

# macOS 26 için Icon Composer ikonu (gri çerçeve olmasın diye) -> Assets.car
IK="$OUT/ikon"; mkdir -p "$IK"
xcrun actool Kaynak/AppIcon.icon --compile "$IK" --platform macosx --minimum-deployment-target 12.0 \
  --app-icon AppIcon --output-partial-info-plist "$IK/partial.plist" \
  --errors --warnings --notices --output-format human-readable-text || echo "UYARI: actool başarısız"
ls -la "$IK"
if [ -f "$IK/Assets.car" ]; then
  cp "$IK/Assets.car" "$APP/Contents/Resources/"
  xcrun assetutil --info "$APP/Contents/Resources/Assets.car" | grep -E '"(Name|RenditionName|AssetType|Idiom|PixelWidth)"' | sort | uniq -c | head -30 || true
else
  echo "UYARI: Assets.car oluşmadı"
fi

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
(cd "$OUT" && ditto -c -k --keepParent "PNG Yap.app" "PNG-Yap.zip")
echo "Hazır: $OUT/PNG-Yap.zip"
