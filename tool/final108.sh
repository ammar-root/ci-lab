#!/bin/bash
# final108: is the Cloudflare wall our host or the bench? Chrome vs our host, three chess.com pages.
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
adb shell pm list packages | grep -iE "chrome|browser" | tee "$OUT/01_browsers.txt"
adb shell dumpsys package com.google.android.webview 2>/dev/null | grep -m1 versionName | tee -a "$OUT/01_browsers.txt"

# 1. a real browser on the same emulator, same IP
if adb shell pm list packages | grep -q com.android.chrome; then
  adb shell am start -a android.intent.action.VIEW -d "https://www.chess.com/analysis" >/dev/null 2>&1
  sleep 22
  pair "$OUT/30_chrome22"
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 2
fi

# 2. our host, two other chess.com pages
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$HOST" --es url "https://www.chess.com/play/computer" >/dev/null 2>&1
sleep 20
pair "$OUT/40_computer"
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$HOST" --es url "https://www.chess.com/puzzles" >/dev/null 2>&1
sleep 20
pair "$OUT/50_puzzles"
adb logcat -d -s LiveChess:V chromium:V '*:S' > "$OUT/60_log.txt"
grep -E "LiveChess" "$OUT/60_log.txt" | tail -20 | tee "$OUT/61_livechess.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
grep -o "source: https://www.chess.com[^ ]*" "$OUT/60_log.txt" | sort -u | head -10 | tee "$OUT/63_chesscom_console.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10 | tee "$OUT/70_crash.txt"
