#!/bin/bash
# final113: probe3 on the bench - the lobby card, the helper's chooser, and what the page reports.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HELPER=com.chessimprovement.chessis.online.livechess.LiveChessActivity
LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$LOBBY" --ez host true --ez nogame true >/dev/null 2>&1
sleep 10
pair "$OUT/10_lobby"
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$HELPER" >/dev/null 2>&1
sleep 6
pair "$OUT/20_chooser"
tapf "$OUT/20_chooser.xml" "Analysis" || echo "chooser button not found"
sleep 10
pair "$OUT/30_page10"
sleep 14
pair "$OUT/31_page24"
adb logcat -d -s LiveChess:V chromium:V '*:S' > "$OUT/60_log.txt"
grep -E "LiveChess" "$OUT/60_log.txt" | tail -12 | tee "$OUT/61_livechess.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -6 | tee "$OUT/70_crash.txt"
