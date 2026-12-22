#!/bin/bash
# three.js sıvı sahnesini tek dosyalık Kaynak/sivi.html olarak paketler (Linux/macOS, node gerekir).
# Kullanım: araclar/sivi_yap.sh <three ve esbuild kurulu node_modules klasörünün üstü>
set -euo pipefail
cd "$(dirname "$0")/.."
NM="${1:-$PWD/web}"
NODE_PATH="$NM/node_modules" "$NM/node_modules/.bin/esbuild" web/sivi.js --bundle --minify --format=iife \
  --target=safari15 --legal-comments=eof --outfile=/tmp/sivi.min.js --resolve-extensions=.js --alias:three="$NM/node_modules/three/build/three.module.js"
python3 - "$PWD/web/sablon.html" /tmp/sivi.min.js "$PWD/Kaynak/sivi.html" <<'PY'
import sys
s = open(sys.argv[1], encoding='utf-8').read()
j = open(sys.argv[2], encoding='utf-8').read().replace('</script', '<\\/script')
open(sys.argv[3], 'w', encoding='utf-8').write(s.replace('/*SIVI*/', j))
PY
ls -la Kaynak/sivi.html
