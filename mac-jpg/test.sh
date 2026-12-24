#!/bin/bash
# JPG Yap testleri (macOS'ta, yap.sh'tan sonra). Test görselleri PNG Yap'ın klasörlerinden okunur (değiştirilmez).
set -uo pipefail
cd "$(dirname "$0")"
APP="$PWD/build/JPG Yap.app"
BIN="$APP/Contents/MacOS/JPGYap"
GORSEL=../mac-png/test-gorselleri
PSB=../mac-png/test-psb
HATA=0
kontrol() { if eval "$2"; then echo "GEÇTİ: $1"; else echo "KALDI: $1"; HATA=1; fi; }
boyut() { sips -g pixelWidth -g pixelHeight "$1" | awk '/pixel/{printf "%s ", $2}'; }
bicim() { sips -g format "$1" | awk '/format/{print $2}'; }
uzay() { sips -g space "$1" | awk '/space/{print $2}'; }
python3 -m venv /tmp/v >/dev/null && /tmp/v/bin/pip -q install pillow >/dev/null
PY=/tmp/v/bin/python

T=$(mktemp -d)/t1; cp -R "$GORSEL" "$T"
for f in png tiff heic psd gif bmp; do
  sips -s format $f "$T/kaynak.png" --out "$T/ornek.$f" >/dev/null || echo "uyarı: $f üretilemedi"
done
# CMYK TIFF (JPG girdisi atlandığı için CMYK'yi TIFF ile dene)
sips -s format tiff "$T/cmyk.jpg" --out "$T/cmyk-tiff.tiff" >/dev/null || true
# EXIF ile döndürülmüş fotoğrafı HEIC yap (döndürme bilgisi korunur)
sips -s format heic "$T/alt-klasor/donuk.jpg" --out "$T/alt-klasor/donuk.heic" >/dev/null || true
rm -f "$T/alt-klasor/donuk.jpg"
lipo -archs "$BIN"
echo "--- Komut satırı testi"
"$BIN" --cli "$T"; kontrol "cli çıkış kodu" "[ $? -eq 0 ]"
for f in kaynak.png ornek.png ornek.tiff ornek.heic ornek.psd ornek.gif ornek.bmp saydam.webp cmyk-tiff.tiff alt-klasor/donuk.heic; do
  p="$T/${f%.*}.jpg"
  kontrol "$f -> jpg" "[ -f '$p' ] && [ \"\$(bicim '$p')\" = jpeg ]"
done
kontrol "aynı adlı görseller birbirini ezmez (6 ornek jpg)" "[ \$(ls '$T' | grep -c '^ornek.*\\.jpg\$') -eq 6 ]"
kontrol "JPG girdileri atlanır (cmyk.jpg'nin kopyası yok)" "[ ! -f '$T/cmyk 2.jpg' ]"
kontrol "boyut korunur" "[ \"\$(boyut '$T/kaynak.jpg')\" = '300 200 ' ]"
kontrol "döndürme uygulanır" "[ \"\$(boyut '$T/alt-klasor/donuk.jpg')\" = '200 300 ' ]"
kontrol "CMYK -> RGB" "[ \"\$(uzay '$T/cmyk-tiff.jpg')\" = RGB ]"
kontrol "saydam yer beyaz olur (webp)" "$PY araclar/jpg_kontrol.py '$T/saydam.jpg' beyaz-kose"
kontrol "saydam görselin rengi doğru" "$PY araclar/jpg_kontrol.py '$T/saydam.jpg' renkli-orta"
kontrol "kalite yaklaşık %90" "$PY araclar/jpg_kontrol.py '$T/kaynak.jpg' kalite"
kontrol "RGB çıktı" "$PY araclar/jpg_kontrol.py '$T/ornek.jpg' rgb"
"$BIN" --cli "$T/ornek.png" >/dev/null
kontrol "üstüne yazmaz, 'ornek 2.jpg' yapar" "[ -f '$T/ornek 2.jpg' ]"
kontrol "orijinaller duruyor" "[ -f '$T/ornek.png' ] && [ -f '$T/kaynak.png' ] && [ -f '$T/cmyk.jpg' ]"

echo "--- Küçültme testi"
K=$(mktemp -d)/k; cp -R "$GORSEL" "$K"
mkdir -p "$K/k80" "$K/k50" "$K/k20"
cp "$K/kaynak.png" "$K/k80/foto.png"; cp "$K/kaynak.png" "$K/k50/foto.png"; cp "$K/kaynak.png" "$K/k20/foto.png"
cp "$K/saydam.webp" "$K/k50/"; cp "$PSB/derin.psb" "$PSB/gri.psb" "$K/k50/"
sips -s format heic "$K/alt-klasor/donuk.jpg" --out "$K/k50/donuk.heic" >/dev/null || true
"$BIN" --cli --olcek 0.8 "$K/k80" >/dev/null; "$BIN" --cli --olcek 0.5 "$K/k50"; "$BIN" --cli --olcek 0.2 "$K/k20" >/dev/null
kontrol "%80 küçültme (300x200 -> 240x160)" "[ \"\$(boyut '$K/k80/foto.jpg')\" = '240 160 ' ]"
kontrol "%50 küçültme (150x100)" "[ \"\$(boyut '$K/k50/foto.jpg')\" = '150 100 ' ]"
kontrol "%20 küçültme (60x40)" "[ \"\$(boyut '$K/k20/foto.jpg')\" = '60 40 ' ]"
kontrol "%50 döndürülmüş fotoğraf (100x150)" "[ \"\$(boyut '$K/k50/donuk.jpg')\" = '100 150 ' ]"
kontrol "%50 saydam yer beyaz" "$PY araclar/jpg_kontrol.py '$K/k50/saydam.jpg' beyaz-kose"
kontrol "%50 16 bit PSB (150x100)" "[ \"\$(boyut '$K/k50/derin.jpg')\" = '150 100 ' ]"
kontrol "%50 gri PSB (150x100)" "[ \"\$(boyut '$K/k50/gri.jpg')\" = '150 100 ' ]"
"$BIN" --cli "$K/kaynak.png" >/dev/null
kontrol "seçim yoksa orijinal boyut (300x200)" "[ \"\$(boyut '$K/kaynak.jpg')\" = '300 200 ' ]"

echo "--- PSB / PSD testi"
P=$(mktemp -d)/psb; cp -R "$PSB" "$P"
"$BIN" --cli "$P"; kontrol "psb cli (kendi okuyucu)" "[ $? -eq 0 ]"
$PY araclar/psb_kontrol.py "$P" || HATA=1
rm -f "$P"/*.jpg
echo "  (macOS okuyucusuyla)"
JPGYAP_MACOS_PSD=1 "$BIN" --cli "$P"; kontrol "psb cli (macOS okuyucusu)" "[ $? -eq 0 ]"
$PY araclar/psb_kontrol.py "$P" || HATA=1

echo "--- macOS'un bozuk okuduğu PSD türleri (ek kanal, spot, 16 bit), orijinal ve %50"
Z=$(mktemp -d)/zor; $PY ../mac-png/araclar/psd_zor.py yap "$Z"
"$BIN" --cli "$Z"; kontrol "zor psd cli" "[ $? -eq 0 ]"
$PY ../mac-png/araclar/psd_zor.py kontrol "$Z" jpg || HATA=1
Z5=$(mktemp -d)/zor5; $PY ../mac-png/araclar/psd_zor.py yap "$Z5"
"$BIN" --cli --olcek 0.5 "$Z5" >/dev/null
for f in "$Z5"/*.jpg; do kontrol "%50 $(basename "$f") (400x100)" "[ \"\$(boyut '$f')\" = '400 100 ' ]"; done

echo "--- Tam matris (tüm türler × Orijinal/%80/%50/%20, dev PSB'ler dahil)"
MATRIS_BUYUK=1 MATRIS_ORNEK="$PWD/build/ekran" ../mac-png/araclar/matris.sh "$BIN" jpg || HATA=1

calisiyor_mu() { pgrep -f "JPG Yap.app/Contents/MacOS/JPGYap" >/dev/null; }
mkdir -p build/ekran

echo "--- İkona bırakma testi (pencere açmadan)"
G=$(mktemp -d)/t2; cp -R "$GORSEL" "$G"; cp "$PSB/renk.psb" "$G/"
sips -s format heic "$G/alt-klasor/donuk.jpg" --out "$G/alt-klasor/donuk.heic" >/dev/null || true
open -a "$APP" "$G/kaynak.png" "$G/saydam.webp" "$G/renk.psb"
sleep 0.4; screencapture -x build/ekran/birakirken.png || true
for i in $(seq 1 30); do [ -f "$G/kaynak.jpg" ] && [ -f "$G/saydam.jpg" ] && [ -f "$G/renk.jpg" ] && break; sleep 0.5; done
kontrol "dosya bırakınca çevirir (psb dahil)" "[ -f '$G/kaynak.jpg' ] && [ -f '$G/saydam.jpg' ] && [ -f '$G/renk.jpg' ]"
for i in $(seq 1 20); do calisiyor_mu || break; sleep 0.5; done
kontrol "iş bitince kendini kapatır" "! calisiyor_mu"
open -a "$APP" "$G/alt-klasor"
for i in $(seq 1 20); do [ -f "$G/alt-klasor/donuk.jpg" ] && [ -f "$G/alt-klasor/donuk 2.jpg" ] && break; sleep 0.5; done
kontrol "klasör bırakınca çevirir (donuk.jpg'nin üstüne yazmaz)" "[ -f '$G/alt-klasor/donuk 2.jpg' ]"
for i in $(seq 1 20); do calisiyor_mu || break; sleep 0.5; done
kontrol "klasörden sonra da kapanır" "! calisiyor_mu"

echo "--- Dev PSB ikona bırakılınca: uygulama ancak dosya klasöre tam girince bitirir"
/tmp/mv/bin/python -I -c "
import sys, numpy as np; sys.path.insert(0, '../mac-png/araclar'); import matris
rgb, al = matris.icerik(12807, 3203)
sp = ((np.arange(12807)[None, :] * 7 + np.arange(3203)[:, None] * 3) % 256).astype(np.uint8)
matris.psd(sys.argv[1], 3, [rgb[..., i].astype(np.uint16) * 257 for i in range(3)] + [al.astype(np.uint16) * 257, sp.astype(np.uint16) * 257], 16, surum=2, alfa=True, hizli=True)
" "$G/dev.psb"
open -a "$APP" "$G/dev.psb"; sleep 1
for i in $(seq 1 240); do calisiyor_mu || break; sleep 0.5; done
kontrol "dev PSB: uygulama kapandığında çıktı klasörde" "[ -s '$G/dev.jpg' ]"
kontrol "dev PSB: geçici dosya kalmadı" "[ \$(find '$G' -name '*.yapiliyor' | wc -l) -eq 0 ]"
b1=$(stat -f %z "$G/dev.jpg" 2>/dev/null); sleep 2; b2=$(stat -f %z "$G/dev.jpg" 2>/dev/null)
kontrol "dev PSB: dosya tam yazılmış (boyutu değişmiyor, açılıyor)" "[ -n '$b1' ] && [ '$b1' = '$b2' ] && [ \"\$(boyut '$G/dev.jpg')\" = '12807 3203 ' ]"

echo "--- PNG Yap ile yan yana"
kontrol "paket kimliği farklı" "[ \"\$(defaults read '$APP/Contents/Info' CFBundleIdentifier)\" = com.feridunakgungor.jpgyap ]"

echo "--- Tıklayıp açma testi (pencere açılır)"
open "$APP"; sleep 3
kontrol "tıklayınca açık kalır" "calisiyor_mu"
screencapture -x build/ekran/pencere.png || echo "ekran görüntüsü alınamadı"
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true' 2>&1 || true
sleep 2
screencapture -x build/ekran/pencere-koyu.png || true
osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to false' 2>&1 || true
sleep 1
osascript -e 'tell application "System Events" to tell process "JPG Yap" to click menu item "JPG Yap Hakkında" of menu 1 of menu bar item 2 of menu bar 1' 2>&1 || true
sleep 1
screencapture -x build/ekran/hakkinda.png || true
osascript -e 'quit app "JPG Yap"' || true
# Finder/Dock'taki ikonu da görmek için uygulamanın ikonunu dışa aktar
sips -s format png "$APP/Contents/Resources/AppIcon.icns" --out build/ekran/ikon.png >/dev/null 2>&1 || true
exit $HATA
