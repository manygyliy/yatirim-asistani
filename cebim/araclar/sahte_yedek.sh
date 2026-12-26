#!/bin/bash
# Test için AppleMobileBackup yerine geçer. Şifreyi hiçbir yere yazmaz.
# Gerekenler: CEBIM_BIN (Cebim ikili dosyası), CEBIM_YEDEK_KLASOR, CEBIM_SAHTE_IZ (yapılanların listesi)
islem=""; hedef=""; yeni=""
while [ $# -gt 0 ]; do
  case "$1" in
    -b|--backup) islem=yedek ;;
    -C|--change) islem=sifre; shift ;;
    -P|--password) yeni="$2"; shift ;;
    -t|--target) hedef="$2"; shift ;;
  esac
  shift
done
case "$islem" in
  yedek)
    [ "${CEBIM_SAHTE_BOSA:-}" = 1 ] && { echo "Device Agent refused to backup"; exit 0; }
    echo "Backing up $hedef"; sleep 2; echo "Backup step 1"; sleep 1
    if [ -f "$CEBIM_YEDEK_KLASOR/.sifre" ]; then "$CEBIM_BIN" --test yedekyap "$CEBIM_YEDEK_KLASOR" "$hedef" "$(cat "$CEBIM_YEDEK_KLASOR/.sifre")"
    else "$CEBIM_BIN" --test yedekyap "$CEBIM_YEDEK_KLASOR" "$hedef"; fi
    echo "yedek $hedef" >> "$CEBIM_SAHTE_IZ"; exit 0 ;;
  sifre)
    if [ -n "$yeni" ]; then printf '%s' "$yeni" > "$CEBIM_YEDEK_KLASOR/.sifre"; echo "sifre-kondu $hedef" >> "$CEBIM_SAHTE_IZ"
    else rm -f "$CEBIM_YEDEK_KLASOR/.sifre"; echo "sifre-kalkti $hedef" >> "$CEBIM_SAHTE_IZ"; fi
    echo "Changing password of $hedef"; exit 0 ;;
  *) echo "bilinmeyen"; exit 1 ;;
esac
