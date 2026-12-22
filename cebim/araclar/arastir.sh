#!/bin/bash
# CI'da bilgi toplar (yedekleme aracı nerede, ne seçenekleri var). Sonucu etkilemez.
for p in /Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/Versions/A/AppleMobileDeviceHelper.app/Contents/Resources/AppleMobileBackup \
         /System/Library/PrivateFrameworks/MobileDevice.framework/Versions/A/AppleMobileDeviceHelper.app/Contents/Resources/AppleMobileBackup; do
  echo "== $p"; ls -la "$p" 2>&1
  [ -x "$p" ] && { "$p" 2>&1 | head -80; echo "-- --help"; "$p" --help 2>&1 | head -80; echo "-- strings"; strings "$p" | grep -E '^--?[a-zA-Z]|password|encrypt|Usage|usage|%' | head -120; }
done
ls /Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/Versions/A/AppleMobileDeviceHelper.app/Contents/Resources/ 2>&1 | head -40
nm -gU /Library/Apple/System/Library/PrivateFrameworks/MobileDevice.framework/MobileDevice 2>/dev/null | grep -iE "backup|Copy(Device)?Identifier|ServiceConnection(Send|Receive)" | head -40
exit 0
