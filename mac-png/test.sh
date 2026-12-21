#!/bin/bash
# PNG Yap testleri (macOS'ta, yap.sh'tan sonra).
set -uo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/PNG Yap.app"
BIN="$APP/Contents/MacOS/PNGYap"
HATA=0
kontrol() { if eval "$2"; then echo "GEÇTİ: $1"; else echo "KALDI: $1"; HATA=1; fi; }
boyut() { sips -g pixelWidth -g pixelHeight "$1" | awk '/pixel/{printf "%s ", $2}'; }
bicim() { sips -g format "$1" | awk '/format/{print $2}'; }
uzay() { sips -g space "$1" | awk '/space/{print $2}'; }

T=$(mktemp -d)/t1; cp -R test-gorselleri "$T"
for f in jpeg tiff heic psd gif bmp; do
  sips -s format $f "$T/kaynak.png" --out "$T/ornek.$f" >/dev/null || echo "uyarı: $f üretilemedi"
done
mv "$T/ornek.jpeg" "$T/ornek.jpg"
lipo -archs "$BIN"
echo "--- Komut satırı testi"
"$BIN" --cli "$T"; kontrol "cli çıkış kodu" "[ $? -eq 0 ]"
for f in ornek.jpg ornek.tiff ornek.heic ornek.psd ornek.gif ornek.bmp saydam.webp cmyk.jpg alt-klasor/donuk.jpg; do
  p="$T/${f%.*}.png"
  kontrol "$f -> png" "[ -f '$p' ] && [ \"\$(bicim '$p')\" = png ]"
done
kontrol "aynı adlı görseller birbirini ezmez (6 png)" "[ \$(ls '$T' | grep -c '^ornek.*\\.png\$') -eq 6 ]"
kontrol "boyut korunur" "[ \"\$(boyut '$T/ornek.png')\" = '300 200 ' ]"
kontrol "döndürme uygulanır" "[ \"\$(boyut '$T/alt-klasor/donuk.png')\" = '200 300 ' ]"
kontrol "CMYK -> RGB" "[ \"\$(uzay '$T/cmyk.png')\" = RGB ]"
kontrol "saydamlık kalır" "sips -g hasAlpha '$T/saydam.png' | grep -q yes"
kontrol "kaynak.png'ye dokunulmaz (kopya yok)" "[ ! -f '$T/kaynak 2.png' ]"
"$BIN" --cli "$T/ornek.jpg" >/dev/null
kontrol "üstüne yazmaz, 'ornek 2.png' yapar" "[ -f '$T/ornek 2.png' ]"
kontrol "orijinaller duruyor" "[ -f '$T/ornek.jpg' ] && [ -f '$T/cmyk.jpg' ]"

echo "--- Uygulama (ikonuna bırakma) testi"
G=$(mktemp -d)/t2; cp -R test-gorselleri "$G"
sips -s format jpeg "$G/kaynak.png" --out "$G/foto.jpg" >/dev/null
open -a "$APP" "$G/foto.jpg" "$G/saydam.webp"
for i in $(seq 1 30); do [ -f "$G/foto.png" ] && [ -f "$G/saydam.png" ] && break; sleep 1; done
kontrol "dosya bırakınca çevirir" "[ -f '$G/foto.png' ] && [ -f '$G/saydam.png' ]"
open -a "$APP" "$G/alt-klasor"
for i in $(seq 1 20); do [ -f "$G/alt-klasor/donuk.png" ] && break; sleep 1; done
kontrol "klasör bırakınca çevirir" "[ -f '$G/alt-klasor/donuk.png' ]"
sleep 2
mkdir -p build/ekran
screencapture -x build/ekran/pencere.png || echo "ekran görüntüsü alınamadı"
osascript -e 'tell application "PNG Yap" to activate' -e 'delay 1' \
  -e 'tell application "System Events" to tell process "PNG Yap" to click menu item "PNG Yap Hakkında" of menu 1 of menu bar item 2 of menu bar 1' 2>&1 || true
sleep 1
screencapture -x build/ekran/hakkinda.png || true
osascript -e 'quit app "PNG Yap"' || true
exit $HATA
