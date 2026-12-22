#!/bin/bash
# Cebim'i derler, ikon ekler, imzalar ve zipler (macOS'ta çalışır).
set -euo pipefail
cd "$(dirname "$0")"
OUT=build
APP="$OUT/Cebim.app"
rm -rf "$OUT"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
sw_vers; xcodebuild -version || true
for a in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$a-apple-macos12.0" Kaynak/*.swift -o "$OUT/Cebim-$a"
done
lipo -create "$OUT/Cebim-arm64" "$OUT/Cebim-x86_64" -output "$APP/Contents/MacOS/Cebim"
cp Kaynak/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Eski macOS için .icns
IS="$OUT/AppIcon.iconset"; mkdir -p "$IS"
for s in 16 32 128 256 512; do
  sips -z $s $s Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}.png" >/dev/null
  d=$((s*2)); sips -z $d $d Kaynak/AppIcon-1024.png --out "$IS/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$IS" -o "$APP/Contents/Resources/AppIcon.icns"

# macOS 26 için Icon Composer ikonu -> Assets.car
IK="$OUT/ikon"; mkdir -p "$IK"
xcrun actool Kaynak/AppIcon.icon --compile "$IK" --platform macosx --minimum-deployment-target 12.0 \
  --app-icon AppIcon --output-partial-info-plist "$IK/partial.plist" \
  --errors --warnings --notices --output-format human-readable-text || echo "UYARI: actool başarısız"
if [ -f "$IK/Assets.car" ]; then cp "$IK/Assets.car" "$APP/Contents/Resources/"; else echo "UYARI: Assets.car oluşmadı"; fi

codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
# Tek dosya: Cebim.dmg (çift tıkla, Cebim'i aç ya da Uygulamalar'a sürükle)
DMG="$OUT/dmg"; mkdir -p "$DMG"
cp -R "$APP" "$DMG/"
ln -s /Applications "$DMG/Uygulamalar"
hdiutil create -volname "Cebim" -srcfolder "$DMG" -fs HFS+ -format UDZO -ov "$OUT/Cebim.dmg"
hdiutil verify "$OUT/Cebim.dmg"
echo "Hazır: $OUT/Cebim.dmg"
