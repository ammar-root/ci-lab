#!/bin/bash
# final99: a real move on the app's own board, then its own analysis bar; then the app's own bot mode
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
top() { adb shell dumpsys activity activities | grep -E "topResumedActivity" | head -2; }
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
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 60
pair "$OUT/10_first"
for n in 1 2 3 4 5; do
  if grep -q 'Pick your board style' "$OUT/10_first.xml"; then tapf "$OUT/10_first.xml" "(?i)continue" >/dev/null 2>&1; sleep 4; pair "$OUT/10_first";
  elif grep -qE "What's your level|^Close$" "$OUT/10_first.xml"; then tapf "$OUT/10_first.xml" "^Close$" >/dev/null 2>&1; sleep 4; pair "$OUT/10_first";
  else break; fi
done
sleep 4; pair "$OUT/20_board"
# e2-e4 on the app's own board, measured from this dump: squares 135 px, a8 at 0,510
adb shell input tap 607 1387 >/dev/null 2>&1; sleep 2
adb shell input tap 607 1117 >/dev/null 2>&1; sleep 14
pair "$OUT/30_move"; top | tee "$OUT/30_top.txt"
echo "== texts after the move"; head -20 "$OUT/30_move.xml.txt" | tee "$OUT/30_texts.txt"
echo "== eval-shaped text"; grep -E "^[+-]?[0-9]+\.[0-9]+$|^[+-]?M[0-9]+$|^[0-9]+$" "$OUT/30_move.xml.txt" | head -5 | tee "$OUT/30_eval.txt"
# the app's own bot mode, from its own drawer
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/40_drawer"
tapf "$OUT/40_drawer.xml" "(?i)play chess" || echo "no Play Chess row"
sleep 5; pair "$OUT/41_bot"; top | tee "$OUT/41_top.txt"
head -20 "$OUT/41_bot.xml.txt" | tee "$OUT/41_texts.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
