#!/bin/zsh
# Bekçiyi macOS zamanlayıcısına kurar (her 5 dakikada bir çalışır).
set -e
cd "$(dirname "$0")/.."
DEST="$HOME/Library/LaunchAgents/com.yatirimasistani.bekci.plist"
mkdir -p veri "$HOME/Library/LaunchAgents"
launchctl bootout "gui/$(id -u)" "$DEST" 2>/dev/null || true
cp launchd/com.yatirimasistani.bekci.plist "$DEST"
launchctl bootstrap "gui/$(id -u)" "$DEST"
echo "Bekçi kuruldu: $DEST"
