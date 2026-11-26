#!/bin/zsh
# Bekçiyi durdurur ve kaldırır.
DEST="$HOME/Library/LaunchAgents/com.yatirimasistani.bekci.plist"
launchctl bootout "gui/$(id -u)" "$DEST" 2>/dev/null || true
rm -f "$DEST"
echo "Bekçi kaldırıldı."
