#!/bin/bash
# Damla'yı bu Mac'te derler ve ~/Applications içine koyar. Yönetici şifresi istemez.
set -euo pipefail
cd "$(dirname "$0")"

if [ "$(uname)" != "Darwin" ]; then echo "Bu betik yalnızca Mac'te çalışır."; exit 1; fi
if [ "$(sw_vers -productVersion | cut -d. -f1)" -lt 14 ]; then echo "macOS 14 veya üstü gerekiyor."; exit 1; fi
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install || true
  echo "Apple'ın araç penceresi açıldı. Yükle'ye bas, bitince bu komutu tekrar çalıştır."
  exit 1
fi

BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
APP="$BUILD/Damla.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "Derleniyor, bir dakika sürebilir..."
xcrun swiftc -O -swift-version 5 -parse-as-library -module-name Damla -target "$(uname -m)-apple-macos14.0" \
  Kaynak/*.swift -o "$APP/Contents/MacOS/Damla"
cat Info.plist > "$APP/Contents/Info.plist"
cat AppIcon.icns > "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

TARGET="$HOME/Applications/Damla.app"
mkdir -p "$HOME/Applications"
if pkill -x Damla; then sleep 1; fi
rm -rf "$TARGET"
ditto "$APP" "$TARGET"
# Yeni derlemede eski izinler geçersiz kalır; yalnızca Damla için sıfırlanır.
# Takvim özelliği kaldırıldı; verilmiş izni de geri alınır.
for izin in ScreenCapture AppleEvents Calendar; do
  tccutil reset "$izin" app.damla.menubar >/dev/null 2>&1 || true
done
open "$TARGET"
echo "Hazır. Damla menü çubuğunda."
