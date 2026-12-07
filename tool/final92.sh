#!/bin/bash
# final92: preview88 - clear any first-run sheet, then lobby -> "Sign in with Lichess", and follow it
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
shot_now() { adb exec-out screencap -p > "$1"; }
pair() { shot_now "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
top() { adb shell dumpsys activity activities | grep -E "topResumedActivity|mResumedActivity" | head -4; }
clearsheets() { local n=0 f="$1"; while [ $n -lt 6 ]; do if grep -qE "Pick your board style|What's your level|first game|Welcome" "$f.xml"; then tapf "$f.xml" "^Close$" || tapf "$f.xml" "(?i)close"; n=$((n+1)); sleep 3; pair "$f"; else break; fi; done; echo "sheets closed: $n"; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
sleep 140
pair "$OUT/50_coldstart"
clearsheets "$OUT/50_coldstart"
pair "$OUT/51_cleared"
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3
pair "$OUT/60_drawer"
if ! grep -q 'Play online on Lichess' "$OUT/60_drawer.xml"; then echo "no Online row yet; clearing sheets and reopening"; clearsheets "$OUT/60_drawer"; adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/60b_drawer"; fi
if ! grep -q 'Play online on Lichess' "$OUT/60b_drawer.xml" && ! grep -q 'Play online on Lichess' "$OUT/60_drawer.xml"; then echo "DRAWER NEVER SHOWED THE ONLINE ROW"; exit 2; fi
adb shell input tap 367 1920 >/dev/null 2>&1; sleep 4
pair "$OUT/61_lobby"; top | tee "$OUT/61_top.txt"
clearsheets "$OUT/61_lobby"
adb logcat -c
echo "== tap Sign in with Lichess"; tapf "$OUT/61_lobby.xml" "Sign in with Lichess" | tee "$OUT/62_tap.txt"
sleep 3; pair "$OUT/62_signin_3s"; top | tee "$OUT/62_top.txt"
sleep 7; pair "$OUT/63_signin_10s"; top | tee "$OUT/63_top.txt"
sleep 10; pair "$OUT/64_signin_20s"; top | tee "$OUT/64_top.txt"
adb shell dumpsys window windows | grep -E "mCurrentFocus|mFocusedApp" | tee "$OUT/64_focus.txt"
adb logcat -d > "$OUT/signin_logcat.txt"
grep -iE "START u0|Displayed|lichess|oauth|CustomTabs|WebView|token" "$OUT/signin_logcat.txt" | tail -80 | tee "$OUT/signin_log_grep.txt"
adb shell dumpsys activity activities | grep -E "ActivityRecord.*chessis" | head -20 | tee "$OUT/64_activities.txt"
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -20
cat "$OUT/64_signin_20s.xml.txt"
