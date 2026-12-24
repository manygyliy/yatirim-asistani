#!/bin/bash
# Tam test matrisi: tüm girdi türleri × tüm küçültme seçenekleri (Orijinal, %80, %50, %20).
# Kullanım: matris.sh UYGULAMA_İKİLİSİ png|jpg   (MATRIS_BUYUK=1 ile dev PSB'ler de)
set -uo pipefail
BIN=$1; UZ=$2; A=$(cd "$(dirname "$0")" && pwd)
python3 -m venv /tmp/mv >/dev/null 2>&1 && /tmp/mv/bin/pip -q install numpy pillow tifffile imagecodecs >/dev/null
PY=/tmp/mv/bin/python
G=$(mktemp -d)/girdi; $PY -I "$A/matris.py" yap "$G" ${MATRIS_BUYUK:+--buyuk} || exit 1
# macOS'un kendi yazıcısıyla üretilenler (HEIC, GIF, BMP, Apple PSD, 16 bit PNG, P3 profilli PNG)
$PY -I -c "
import json; T=json.load(open('$G/_ref/tablo.json'))
for ad,t in T.items():
    if 'sips_kaynak' in t: print(ad, t['sips_kaynak'], t['sips_bicim'], int(t.get('sips_profil', False)))
" | while read ad kaynak bicim profil; do
  if [ "$profil" = 1 ]; then
    cp "$G/$kaynak" "$G/$ad"; sips --assignProfile "/System/Library/ColorSync/Profiles/Display P3.icc" "$G/$ad" >/dev/null 2>&1 \
      || sips -e "/System/Library/ColorSync/Profiles/Display P3.icc" "$G/$ad" >/dev/null 2>&1 || echo "uyarı: profil atanamadı"
  else
    sips -s format $bicim "$G/$kaynak" --out "$G/$ad" >/dev/null 2>&1 || echo "uyarı: $ad üretilemedi"
  fi
done
rm -f "$G/_tmp16.tif"
# CMYK'nin doğru görünümü: macOS'un renk dönüşümüyle düz CMYK TIFF'ten (uygulamaların kullandığı dönüşümün aynısı)
for k in "" b_; do [ -f "$G/_ref/${k}cmyk.tif" ] && sips -s format png "$G/_ref/${k}cmyk.tif" --out "$G/_ref/${k}cmyk_sips.png" >/dev/null; done
HATA=0
for olcek in 1.0 0.8 0.5 0.2; do
  D=$(mktemp -d)/c$olcek; mkdir -p "$D"; find "$G" -maxdepth 1 -type f ! -name '_*' -exec cp {} "$D"/ \;
  if [ $olcek = 1.0 ]; then "$BIN" --cli "$D" > "$D/_log.txt"; else "$BIN" --cli --olcek $olcek "$D" > "$D/_log.txt"; fi
  grep HATA "$D/_log.txt"
  # Yarım/geçici dosya kalmamalı; her çıktı klasöre tam haliyle girmiş olmalı
  kalan=$(find "$D" -name '*.yapiliyor' | wc -l | tr -d ' ')
  if [ "$kalan" = 0 ]; then echo "GEÇTİ: geçici dosya kalmadı (ölçek $olcek)"; else echo "KALDI: $kalan geçici dosya kaldı (ölçek $olcek)"; HATA=1; fi
  bos=$(find "$D" -maxdepth 1 -name "*.$UZ" -size 0 | wc -l | tr -d ' ')
  if [ "$bos" = 0 ]; then echo "GEÇTİ: boş çıktı yok (ölçek $olcek)"; else echo "KALDI: $bos boş çıktı (ölçek $olcek)"; HATA=1; fi
  echo "=== Matris: $UZ, ölçek $olcek"
  $PY -I "$A/matris.py" olc "$G" "$D" $UZ $olcek || HATA=1
  # Göz kontrolü için örnek çıktılar (küçültülmüş kopya)
  if [ -n "${MATRIS_ORNEK:-}" ] && [ $olcek = 0.5 ]; then
    mkdir -p "$MATRIS_ORNEK"
    for k in dev_rgba8_ekkanal dev_cmyk8_spot dev_rgb16 psd_cmyk8_spot psd_lab8 psd_rgb32 tif_cmyk_spot; do
      [ -f "$D/$k.$UZ" ] && sips -s format png -Z 1000 "$D/$k.$UZ" --out "$MATRIS_ORNEK/ornek-$k.png" >/dev/null 2>&1
    done
  fi
  rm -rf "$D"
done
exit $HATA
