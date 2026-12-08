#!/bin/bash
# final266: the Live screen with the analysis actually run - engine answer on the card (eval, depth,
# best line, nodes, think time), the six hint modes photographed on the board one by one, and the
# capture start plus the fair-play state. English and Arabic.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }
top() { local i; for i in 1 2 3 4 5; do adb shell input swipe 540 500 540 1900 200; sleep 1; done; }
down() { local i; for i in 1 2 3 4 5; do adb shell input swipe 540 1900 540 500 200; sleep 1; done; }
clear_sheet() {
  local i
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    grep -q '^Settings' "$OUT/10_first.xml.txt" && { echo "onboard ok" ; return 0; }
    grep -q 'Updating to' "$OUT/10_first.xml.txt" && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Close' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'CONTINUE' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Beginner' && { sleep 6; continue; }
    sleep 5
  done
}
vision() { adb shell am force-stop "$PKG"; sleep 2; adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 8; adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es vision 1 "$@" >/dev/null 2>&1; sleep 14; }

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
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 25
clear_sheet

# ---- English: run the analysis, keep the engine log
adb logcat -c
vision --es lang en
pair "$OUT/240_live_en_top"
tapf "$OUT/240_live_en_top.xml" 'Analyse'
sleep 16
pair "$OUT/241_analysis_en"
adb shell input swipe 540 1500 540 700 300; sleep 2
pair "$OUT/242_analysis_en_scrolled"
adb logcat -d | grep -iE "LiveVision|EngineFeed|uci|bestmove|info depth|FATAL" | tail -60 > "$OUT/243_engine_log.txt"

# ---- six hint modes, board photographed each time
top
i=0
for m in '^Arrow$' '^Thin$' '^Piece$' '^Squares$' '^Dots$' '^Corners$'; do
  i=$((i+1))
  down
  pair "$OUT/25${i}_modes_$i"
  tapf "$OUT/25${i}_modes_$i.xml" "$m" || continue
  sleep 3
  top
  sleep 1
  pair "$OUT/26${i}_board_$i"
done

# ---- capture start and the fair-play state
top; down
pair "$OUT/270_capture_card"
tapf "$OUT/270_capture_card.xml" 'Start capture'
sleep 5
pair "$OUT/271_capture_consent"
tapf "$OUT/271_capture_consent.xml" 'Start now' || tapf "$OUT/271_capture_consent.xml" 'ابدأ الآن'
sleep 6
pair "$OUT/272_capture_after"
adb logcat -d | grep -iE "capture|MediaProjection|FATAL" | tail -30 > "$OUT/273_capture_log.txt"

# ---- Arabic: the same analysis card
vision --es lang ar
pair "$OUT/280_live_ar_top"
tapf "$OUT/280_live_ar_top.xml" 'تحليل الوضع'
sleep 16
pair "$OUT/281_analysis_ar"
adb shell input swipe 540 1500 540 700 300; sleep 2
pair "$OUT/282_analysis_ar_scrolled"
adb shell input swipe 540 1900 540 500 200; sleep 1
adb shell input swipe 540 1900 540 500 200; sleep 1
pair "$OUT/283_ar_fairplay"
adb logcat -d | grep -iE "LiveVision|EngineFeed|FATAL" | tail -40 > "$OUT/284_engine_log_ar.txt"
echo done
