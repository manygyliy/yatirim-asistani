#!/bin/bash
# Teşhis: dev PSB'leri %50 ve orijinal boyutta, kendi okuyucu ve macOS okuyucusuyla çevirip ölçer (macOS).
set -uo pipefail
cd "$(dirname "$0")"
python3 -m venv /tmp/dv >/dev/null && /tmp/dv/bin/pip -q install numpy pillow >/dev/null
PY=/tmp/dv/bin/python
G=$(mktemp -d)/girdi; $PY -I buyuk.py "$G"; ls -la "$G"
JPG="../build/JPG Yap.app/Contents/MacOS/JPGYap"; PNG="../../mac-png/build/PNG Yap.app/Contents/MacOS/PNGYap"
calis() {  # ad uzantı env komut...
  local ad=$1 uz=$2; shift 2
  D=$(mktemp -d)/$ad; mkdir -p "$D"; cp "$G"/*.psb "$D"/
  local t0=$(date +%s); /usr/bin/time -l env "$@" "$D" 2>&1 | grep -E "HATA|maximum resident" ; echo "  süre $(( $(date +%s) - t0 )) sn"
  echo "===== $ad"
  $PY -I olc.py "$G" "$D" $uz
}
calis jpg-50-kendi jpg X=1 "$JPG" --cli --olcek 0.5
calis jpg-50-macos jpg JPGYAP_MACOS_PSD=1 "$JPG" --cli --olcek 0.5
calis jpg-100-kendi jpg X=1 "$JPG" --cli
calis jpg-100-macos jpg JPGYAP_MACOS_PSD=1 "$JPG" --cli
calis png-50-kendi png X=1 "$PNG" --cli --olcek 0.5
calis png-50-macos png PNGYAP_MACOS_PSD=1 "$PNG" --cli --olcek 0.5
calis png-100-macos png PNGYAP_MACOS_PSD=1 "$PNG" --cli
exit 0
