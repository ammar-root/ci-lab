#!/bin/bash
# final104: preview90 - the drawer without Live Chess, and the late onboarding cards watched past 150s
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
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
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
# 1. the drawer, on the app's own screen
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 55
pair "$OUT/10_first"
for n in 1 2 3 4 5; do
  if grep -q 'Pick your board style' "$OUT/10_first.xml"; then tapf "$OUT/10_first.xml" "(?i)continue" >/dev/null 2>&1; sleep 4; pair "$OUT/10_first";
  elif grep -qE "What's your level|^Close$" "$OUT/10_first.xml"; then tapf "$OUT/10_first.xml" "^Close$" >/dev/null 2>&1; sleep 4; pair "$OUT/10_first";
  else break; fi
done
sleep 2; pair "$OUT/20_board"
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/21_drawer"
echo "== drawer rows"; grep -E "Analysis Board|Play Chess|Online|Live Chess|Settings|Openings" "$OUT/21_drawer.xml.txt" | head -10 | tee "$OUT/21_rows.txt"
# 2. our own host, long enough for the late cards
adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
adb logcat -c
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
sleep 150
pair "$OUT/30_cold150"
sleep 30
pair "$OUT/31_cold180"
adb logcat -d -s ChessisOnline:V '*:S' | grep -iE "late sheets|sheets:" | tail -15 | tee "$OUT/32_sheet_log.txt"
head -16 "$OUT/31_cold180.xml.txt" | tee "$OUT/31_texts.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
