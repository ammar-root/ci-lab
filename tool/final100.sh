#!/bin/bash
# final100: the app's own board with the drawer SHUT, a real move, its analysis bar; then bot mode shut
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
top() { adb shell dumpsys activity activities | grep -E "topResumedActivity" | head -2; }
draweropen() { grep -q 'Play Chess' "$1" && grep -q 'Analysis Board' "$1"; }
close_drawer() { local f="$1" n=0; while draweropen "$f.xml" && [ $n -lt 4 ]; do n=$((n+1)); echo "drawer is open (attempt $n): closing"; adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$f"; done; if draweropen "$f.xml"; then echo "drawer still open after $n attempts"; adb shell input keyevent 4 >/dev/null 2>&1; sleep 2; pair "$f"; fi; echo "drawer closed: $(draweropen "$f.xml" && echo no || echo yes)"; }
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
sleep 3; pair "$OUT/20_board"
close_drawer "$OUT/20_board"
pair "$OUT/21_shut"
echo "== 21 texts (drawer shut)"; head -20 "$OUT/21_shut.xml.txt" | tee "$OUT/21_texts.txt"
# e2-e4, with the drawer shut
adb shell input tap 607 1387 >/dev/null 2>&1; sleep 2
adb shell input tap 607 1117 >/dev/null 2>&1; sleep 16
pair "$OUT/30_move"; top | tee "$OUT/30_top.txt"
close_drawer "$OUT/30_move"
pair "$OUT/31_move_shut"
echo "== 31 texts after the move"; head -24 "$OUT/31_move_shut.xml.txt" | tee "$OUT/31_texts.txt"
echo "== eval-shaped text"; grep -E "^[+-]?[0-9]+[.][0-9]+$|^[+-]?M[0-9]+$" "$OUT/31_move_shut.xml.txt" | head -5 | tee "$OUT/31_eval.txt"
# the app's own bot mode
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/40_drawer"
tapf "$OUT/40_drawer.xml" "(?i)play chess" || echo "no Play Chess row"
sleep 6; pair "$OUT/41_bot"; top | tee "$OUT/41_top.txt"
close_drawer "$OUT/41_bot"
pair "$OUT/42_bot_shut"
head -24 "$OUT/42_bot_shut.xml.txt" | tee "$OUT/42_texts.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
