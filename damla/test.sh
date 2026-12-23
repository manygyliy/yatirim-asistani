#!/bin/bash
# Damla'yı açar, çalıştığını ve paneli kontrol eder, ekran görüntüsü alır (yap.sh'tan sonra).
set -uo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/Damla.app"
HATA=0
kontrol() { if eval "$2"; then echo "GEÇTİ: $1"; else echo "KALDI: $1"; HATA=1; fi; }
mkdir -p build/ekran
lipo -archs "$APP/Contents/MacOS/Damla"
kontrol "evrensel (arm64 + x86_64)" "lipo -archs '$APP/Contents/MacOS/Damla' | grep -q arm64 && lipo -archs '$APP/Contents/MacOS/Damla' | grep -q x86_64"
kontrol "görünen sürüm 1.1" "[ \"\$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' '$APP/Contents/Info.plist')\" = 1.1 ]"
kontrol "paket kimliği" "[ \"\$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' '$APP/Contents/Info.plist')\" = app.damla.menubar ]"
kontrol "imza geçerli" "codesign --verify --strict '$APP'"
calisiyor() { pgrep -x Damla >/dev/null; }
open "$APP"; sleep 6
kontrol "açılıyor ve açık kalıyor" "calisiyor"
screencapture -x build/ekran/menu-cubugu.png || true
# Menü çubuğu simgesine tıkla
osascript -e 'tell application "System Events" to tell process "Damla" to click menu bar item 1 of menu bar 2' 2>&1 || \
  osascript -e 'tell application "System Events" to key code 2 using {control down, option down}' 2>&1 || true
sleep 3
screencapture -x build/ekran/panel.png || true
osascript -e 'tell application "System Events" to tell process "Damla" to get name of every window' 2>&1 || true
sleep 2
kontrol "panel açıkken çökmüyor" "calisiyor"
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>&1 || true
sleep 2; screencapture -x build/ekran/panel-koyu.png || true
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 2>&1 || true
log show --last 2m --predicate 'process == "Damla"' --style compact 2>/dev/null | tail -20 || true
ls -la ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i damla || true
pkill -x Damla || true

# Pil sağlığı hesabı, örnek değerlerle
xcrun swiftc -swift-version 5 Kaynak/PilSagligi.swift Kaynak/Supurge.swift testler/main.swift -o build/piltest && build/piltest
kontrol "pil ve Rahatlat hesapları" "build/piltest >/dev/null"

# Bu makinede pil yok: örnek pil değerleriyle derlenmiş bir kopya Durum ekranında açılır, görüntüsü alınır.
ORNEK="$PWD/build/ornek/Damla.app"
mkdir -p "$ORNEK/Contents/MacOS" "$ORNEK/Contents/Resources"
xcrun swiftc -O -swift-version 5 -parse-as-library -module-name Damla -D ORNEK_PIL Kaynak/*.swift -o "$ORNEK/Contents/MacOS/Damla"
cp Info.plist "$ORNEK/Contents/Info.plist"; cp AppIcon.icns "$ORNEK/Contents/Resources/"
codesign --force --sign - --timestamp=none "$ORNEK"
open "$ORNEK"; sleep 6
osascript -e 'tell application "System Events" to tell process "Damla" to click menu bar item 1 of menu bar 2' 2>&1 || \
  osascript -e 'tell application "System Events" to key code 2 using {control down, option down}' 2>&1 || true
sleep 3
screencapture -x build/ekran/pil-ornek.png || true
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>&1 || true
sleep 2; screencapture -x build/ekran/pil-ornek-koyu.png || true
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 2>&1 || true
kontrol "örnek pil kopyası çökmüyor" "calisiyor"
pkill -x Damla || true

# Aynı kopya Disk ekranında
defaults write app.damla.menubar ornekSekme disk
open "$ORNEK"; sleep 6
osascript -e 'tell application "System Events" to tell process "Damla" to click menu bar item 1 of menu bar 2' 2>&1 || \
  osascript -e 'tell application "System Events" to key code 2 using {control down, option down}' 2>&1 || true
sleep 4
screencapture -x build/ekran/disk-ornek.png || true
defaults delete app.damla.menubar ornekSekme 2>/dev/null || true
pkill -x Damla || true

# Ana ekran: Rahatlat bellek zorlanırken çalıştıktan sonraki yazı, açık ve koyu temada
defaults write app.damla.menubar ornekSekme home
defaults write app.damla.menubar ornekNot "Bellek sıkıştırılıyor, Mac idare ediyor"
for tema in pearl wine; do
  defaults write app.damla.menubar tema "$tema"
  open "$ORNEK"; sleep 6
  osascript -e 'tell application "System Events" to key code 2 using {control down, option down}' 2>&1 || true
  sleep 3
  screencapture -x "build/ekran/rahatlat-$tema.png" || true
  pkill -x Damla || true; sleep 1
done
defaults delete app.damla.menubar ornekNot 2>/dev/null || true
defaults delete app.damla.menubar ornekSekme 2>/dev/null || true
defaults delete app.damla.menubar tema 2>/dev/null || true

# Açılış damlası: yavaşlatılmış açılışın ara karesi, üç temada
defaults write app.damla.menubar ornekYavas -bool true
for tema in wine night emerald; do
  defaults write app.damla.menubar tema "$tema"
  open "$ORNEK"; sleep 6
  osascript -e 'tell application "System Events" to key code 2 using {control down, option down}' 2>&1 || true
  sleep 1.4
  screencapture -x "build/ekran/damla-$tema.png" || true
  sleep 6
  screencapture -x "build/ekran/damla-$tema-acik.png" || true
  pkill -x Damla || true; sleep 1
done
defaults delete app.damla.menubar ornekYavas 2>/dev/null || true
defaults delete app.damla.menubar tema 2>/dev/null || true
exit $HATA
