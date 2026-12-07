#!/bin/bash
# final106: the Chess Helper host probe - our own WebView, the cordova_iab bridge, the watchdog,
# and the app's engine answering a position the page posts. Placeholder page, no chess.com yet.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.livechess.LiveChessActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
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
adb shell am start -n "$PKG/$HOST" >/dev/null 2>&1
sleep 6
pair "$OUT/10_probe6"
sleep 8
pair "$OUT/11_probe14"
adb logcat -d -s LiveChess:V '*:S' | tail -40 | tee "$OUT/12_livechess_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10 | tee "$OUT/13_crash.txt"
