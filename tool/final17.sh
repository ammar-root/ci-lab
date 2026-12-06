#!/bin/bash
# Layout proof for the Online game screen: a dummy token (not a credential) makes the screen build
# its game layout; the stream is refused, which is fine, we are judging the arrangement.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 15
adb shell am force-stop "$PKG"; sleep 2
adb shell "mkdir -p /data/data/$PKG/shared_prefs"
adb shell "cat > /data/data/$PKG/shared_prefs/chessis_online.xml" <<'X'
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map><string name="token">dummy_layout_token</string><string name="username">Ammar</string></map>
X
UID=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r'); adb shell chown $UID:$UID /data/data/$PKG/shared_prefs/chessis_online.xml; adb shell chmod 660 /data/data/$PKG/shared_prefs/chessis_online.xml
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es gameId layouttest --es color white > "$OUT/start.log" 2>&1
sleep 10
adb exec-out screencap -p > "$OUT/g_layout.png"
adb logcat -d | grep -E "ChessisOnlineGame|AndroidRuntime|FATAL" | head -20 > "$OUT/g_log.txt"
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es gameId layouttest --es color black > /dev/null 2>&1
sleep 5; adb exec-out screencap -p > "$OUT/g_layout_b.png"
grep -q FATAL "$OUT/g_log.txt" && { echo "PROOF FAILED: crash" | tee -a "$OUT/failures.txt"; exit 1; }
exit 0
