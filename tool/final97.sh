#!/bin/bash
# final97: does the app's own Analysis Board already show the eval bar, and does the late-card watch work
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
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
adb logcat -c
# the app's own screen, not our host
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 145
pair "$OUT/50_board"; top | tee "$OUT/50_top.txt"
adb logcat -d -s ChessisOnline:V '*:S' | grep -iE "late sheets|sheets:|analysis strip|eval" | tail -20 | tee "$OUT/50_sheet_log.txt"
echo "== score views on screen"
grep -E "pbScore|tvScore|llScoreBar|rlScorebar|llAnalysisContainer" "$OUT/50_board.xml.txt" | head -10 | tee "$OUT/50_score.txt"
# a move on the app's own board, so its engine has a position to evaluate
adb shell input tap 607 1453 >/dev/null 2>&1; sleep 2
adb shell input tap 607 1183 >/dev/null 2>&1; sleep 8
pair "$OUT/60_after_move"; top | tee "$OUT/60_top.txt"
echo "== score views after a move"
grep -E "pbScore|tvScore|llScoreBar|rlScorebar|llAnalysisContainer" "$OUT/60_after_move.xml.txt" | head -10 | tee "$OUT/60_score.txt"
adb logcat -d -s ChessisOnline:V '*:S' | tail -60 | tee "$OUT/60_log.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
head -25 "$OUT/60_after_move.xml.txt"
