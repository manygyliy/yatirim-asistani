#!/bin/bash
# Teşhis: zorlu girdileri JPG Yap ve PNG Yap ile çevirip ölçer (macOS).
set -uo pipefail
cd "$(dirname "$0")"
python3 -m venv /tmp/dv >/dev/null && /tmp/dv/bin/pip -q install numpy pillow tifffile imagecodecs >/dev/null
PY=/tmp/dv/bin/python
G=$(mktemp -d)/girdi; $PY -I uret.py "$G" >/dev/null
mkdir -p ../build/teshis
for kip in jpg jpg-kendi png png-kendi; do
  D=$(mktemp -d)/$kip; cp -R "$G" "$D"
  case $kip in
    jpg) "../build/JPG Yap.app/Contents/MacOS/JPGYap" --cli "$D" | grep -v '^OK' ;;
    jpg-kendi) JPGYAP_KENDI_PSD=1 "../build/JPG Yap.app/Contents/MacOS/JPGYap" --cli "$D" | grep -v '^OK' ;;
    png) "../../mac-png/build/PNG Yap.app/Contents/MacOS/PNGYap" --cli "$D" | grep -v '^OK' ;;
    png-kendi) PNGYAP_KENDI_PSD=1 "../../mac-png/build/PNG Yap.app/Contents/MacOS/PNGYap" --cli "$D" | grep -v '^OK' ;;
  esac
  uz=${kip%%-*}
  echo "===== $kip"
  $PY -I olc.py "$G" "$D" $uz
  mkdir -p ../build/teshis/$kip
  for f in "$D"/*.$uz; do sips -Z 900 "$f" --out ../build/teshis/$kip/ >/dev/null 2>&1; done
done
exit 0
