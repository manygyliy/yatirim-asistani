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

echo "--- Küçültme testi"
K=$(mktemp -d)/k; cp -R test-gorselleri "$K"
sips -s format jpeg "$K/kaynak.png" --out "$K/foto.jpg" >/dev/null
mkdir -p "$K/k80" "$K/k50" "$K/k20"
cp "$K/foto.jpg" "$K/k80/"; cp "$K/foto.jpg" "$K/k50/"; cp "$K/foto.jpg" "$K/k20/"; cp "$K/saydam.webp" "$K/k50/"; cp "$K/alt-klasor/donuk.jpg" "$K/k50/"; cp test-psb/derin.psb test-psb/gri.psb "$K/k50/"
"$BIN" --cli --olcek 0.8 "$K/k80" >/dev/null; "$BIN" --cli --olcek 0.5 "$K/k50"; "$BIN" --cli --olcek 0.2 "$K/k20" >/dev/null
kontrol "%80 küçültme (300x200 -> 240x160)" "[ \"\$(boyut '$K/k80/foto.png')\" = '240 160 ' ]"
kontrol "%50 küçültme (150x100)" "[ \"\$(boyut '$K/k50/foto.png')\" = '150 100 ' ]"
kontrol "%20 küçültme (60x40)" "[ \"\$(boyut '$K/k20/foto.png')\" = '60 40 ' ]"
kontrol "%50 döndürülmüş fotoğraf (100x150)" "[ \"\$(boyut '$K/k50/donuk.png')\" = '100 150 ' ]"
kontrol "%50 saydamlık kalır" "sips -g hasAlpha '$K/k50/saydam.png' | grep -q yes"
kontrol "%50 16 bit PSB (150x100)" "[ \"\$(boyut '$K/k50/derin.png')\" = '150 100 ' ]"
kontrol "%50 gri PSB (150x100)" "[ \"\$(boyut '$K/k50/gri.png')\" = '150 100 ' ]"
"$BIN" --cli "$K/foto.jpg" >/dev/null
kontrol "seçim yoksa orijinal boyut (300x200)" "[ \"\$(boyut '$K/foto.png')\" = '300 200 ' ]"

echo "--- PSB / PSD testi"
python3 -m venv /tmp/v >/dev/null && /tmp/v/bin/pip -q install pillow >/dev/null
P=$(mktemp -d)/psb; cp -R test-psb "$P"
"$BIN" --cli "$P"; kontrol "psb cli (kendi okuyucu)" "[ $? -eq 0 ]"
/tmp/v/bin/python araclar/psb_kontrol.py "$P" || HATA=1
rm -f "$P"/*.png
echo "  (macOS okuyucusuyla)"
PNGYAP_MACOS_PSD=1 "$BIN" --cli "$P"; kontrol "psb cli (macOS okuyucusu)" "[ $? -eq 0 ]"
/tmp/v/bin/python araclar/psb_kontrol.py "$P" || HATA=1

echo "--- macOS'un bozuk okuduğu PSD türleri (ek kanal, spot, 16 bit), orijinal ve %50"
Z=$(mktemp -d)/zor; /tmp/v/bin/python araclar/psd_zor.py yap "$Z"
"$BIN" --cli "$Z"; kontrol "zor psd cli" "[ $? -eq 0 ]"
/tmp/v/bin/python araclar/psd_zor.py kontrol "$Z" png || HATA=1
Z5=$(mktemp -d)/zor5; /tmp/v/bin/python araclar/psd_zor.py yap "$Z5"
"$BIN" --cli --olcek 0.5 "$Z5" >/dev/null
for f in "$Z5"/*.png; do kontrol "%50 $(basename "$f") (400x100)" "[ \"\$(boyut '$f')\" = '400 100 ' ]"; done

echo "--- Tam matris (tüm türler × Orijinal/%80/%50/%20, dev PSB'ler dahil)"
MATRIS_BUYUK=1 MATRIS_ORNEK="$PWD/build/ekran" araclar/matris.sh "$BIN" png || HATA=1

calisiyor_mu() { pgrep -f "PNG Yap.app/Contents/MacOS/PNGYap" >/dev/null; }
mkdir -p build/ekran

echo "--- İkona bırakma testi (pencere açmadan)"
G=$(mktemp -d)/t2; cp -R test-gorselleri "$G"; cp test-psb/renk.psb "$G/"
sips -s format jpeg "$G/kaynak.png" --out "$G/foto.jpg" >/dev/null
open -a "$APP" "$G/foto.jpg" "$G/saydam.webp" "$G/renk.psb"
sleep 0.4; screencapture -x build/ekran/birakirken.png || true
for i in $(seq 1 30); do [ -f "$G/foto.png" ] && [ -f "$G/saydam.png" ] && [ -f "$G/renk.png" ] && break; sleep 0.5; done
kontrol "dosya bırakınca çevirir (psb dahil)" "[ -f '$G/foto.png' ] && [ -f '$G/saydam.png' ] && [ -f '$G/renk.png' ]"
for i in $(seq 1 20); do calisiyor_mu || break; sleep 0.5; done
kontrol "iş bitince kendini kapatır" "! calisiyor_mu"
open -a "$APP" "$G/alt-klasor"
for i in $(seq 1 20); do [ -f "$G/alt-klasor/donuk.png" ] && break; sleep 0.5; done
kontrol "klasör bırakınca çevirir" "[ -f '$G/alt-klasor/donuk.png' ]"
for i in $(seq 1 20); do calisiyor_mu || break; sleep 0.5; done
kontrol "klasörden sonra da kapanır" "! calisiyor_mu"

echo "--- Dev PSB ikona bırakılınca: uygulama ancak dosya klasöre tam girince bitirir"
/tmp/mv/bin/python -I -c "
import sys, numpy as np; sys.path.insert(0, 'araclar'); import matris
rgb, al = matris.icerik(12807, 3203)
sp = ((np.arange(12807)[None, :] * 7 + np.arange(3203)[:, None] * 3) % 256).astype(np.uint8)
matris.psd(sys.argv[1], 3, [rgb[..., i].astype(np.uint16) * 257 for i in range(3)] + [al.astype(np.uint16) * 257, sp.astype(np.uint16) * 257], 16, surum=2, alfa=True, hizli=True)
" "$G/dev.psb"
open -a "$APP" "$G/dev.psb"; sleep 1
for i in $(seq 1 240); do calisiyor_mu || break; sleep 0.5; done
kontrol "dev PSB: uygulama kapandığında çıktı klasörde" "[ -s '$G/dev.png' ]"
kontrol "dev PSB: geçici dosya kalmadı" "[ \$(find '$G' -name '*.yapiliyor' | wc -l) -eq 0 ]"
b1=$(stat -f %z "$G/dev.png" 2>/dev/null); sleep 2; b2=$(stat -f %z "$G/dev.png" 2>/dev/null)
kontrol "dev PSB: dosya tam yazılmış (boyutu değişmiyor, açılıyor)" "[ -n '$b1' ] && [ '$b1' = '$b2' ] && [ \"\$(boyut '$G/dev.png')\" = '12807 3203 ' ]"

echo "--- Tıklayıp açma testi (pencere açılır)"
open "$APP"; sleep 3
kontrol "tıklayınca açık kalır" "calisiyor_mu"
screencapture -x build/ekran/pencere.png || echo "ekran görüntüsü alınamadı"
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>&1 || true
sleep 2
screencapture -x build/ekran/pencere-koyu.png || true
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 2>&1 || true
sleep 1
osascript -e 'tell application "System Events" to tell process "PNG Yap" to click menu item "PNG Yap Hakkında" of menu 1 of menu bar item 2 of menu bar 1' 2>&1 || true
sleep 1
screencapture -x build/ekran/hakkinda.png || true
osascript -e 'quit app "PNG Yap"' || true
exit $HATA
