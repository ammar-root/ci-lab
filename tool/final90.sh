#!/bin/bash
# final90: preview88 - what the drawer's Online entry actually does on a cold start, and the analysis entry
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
echo "== cold start top activity"; top | tee "$OUT/50_top.txt"
tapf "$OUT/50_coldstart.xml" "(?i)keep current engine" >/dev/null 2>&1 || echo "no engine sheet on screen"
sleep 3
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3
pair "$OUT/60_drawer"
if ! grep -q 'Play online on Lichess' "$OUT/60_drawer.xml"; then echo "drawer did not show the Online row; tapping the hamburger again"; adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/60b_drawer"; fi
adb logcat -c
echo "== tap Online"; tapf "$OUT/60_drawer.xml" "Play online on Lichess" | tee "$OUT/61_tap.txt"
sleep 2; pair "$OUT/61_online_2s"; top | tee "$OUT/61_top.txt"
sleep 5; pair "$OUT/62_online_7s"; top | tee "$OUT/62_top.txt"
sleep 8; pair "$OUT/63_online_15s"; top | tee "$OUT/63_top.txt"
adb logcat -d > "$OUT/online_logcat.txt"
grep -E "ActivityTaskManager.*(START|Displayed)|chessis|lichess|oauth|CustomTabs|WebView" "$OUT/online_logcat.txt" | tail -100 | tee "$OUT/online_log_grep.txt"
adb shell dumpsys window windows | grep -E "mCurrentFocus|mFocusedApp" | tee "$OUT/63_focus.txt"
adb shell input keyevent 4 >/dev/null 2>&1; sleep 3
pair "$OUT/70_after_back"; top | tee "$OUT/70_top.txt"
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3
pair "$OUT/71_drawer2"
adb logcat -c
echo "== tap Analyze Game"; tapf "$OUT/71_drawer2.xml" "Analyze Game" | tee "$OUT/72_tap.txt"
sleep 3; pair "$OUT/72_analyze_3s"; top | tee "$OUT/72_top.txt"
sleep 6; pair "$OUT/73_analyze_9s"; top | tee "$OUT/73_top.txt"
adb logcat -d > "$OUT/analyze_logcat.txt"
grep -E "ActivityTaskManager.*(START|Displayed)|chessis" "$OUT/analyze_logcat.txt" | tail -60 | tee "$OUT/analyze_log_grep.txt"
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -20
cat "$OUT/63_online_15s.xml.txt"
