#!/bin/bash
# Regression: the app's own board controls still work in the patched build.
# Play Chess -> floating control at the right edge -> its options -> a different theme -> the board.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
W=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | cut -dx -f1); H=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | cut -dx -f2)
echo "screen $W x $H" > "$OUT/screen.txt"
tap_frac() { adb shell input tap $(( ${W%.*} * $1 / 1000 )) $(( ${H%.*} * $2 / 1000 )); sleep 3; }
tap_text() {
  uidump tap_tmp
  local b
  b=$(grep -o "text=\"$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/tap_tmp.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 3; echo "tapped $1"; return 0; fi
  echo "no node $1"; return 1
}
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 4
done
shot r0_home
# the app's own Play Chess
adb shell input swipe 2 $(( ${H%.*} * 750 / 1000 )) $(( ${W%.*} * 900 / 1000 )) $(( ${H%.*} * 750 / 1000 )) 300; sleep 3
shot r1_drawer
tap_text "Play Chess" || tap_text "العب الشطرنج" || true
sleep 6; shot r2_play
# floating control at the right edge of the board
tap_frac 975 175; shot r3_float
uidump r3
grep -o 'text="[^"]*"' "$OUT/r3.xml" | head -40 > "$OUT/r3_texts.txt" 2>&1
cat "$OUT/r3_texts.txt"
# the grid control at the top right
tap_frac 960 90; shot r4_grid
uidump r4
grep -o 'text="[^"]*"' "$OUT/r4.xml" | head -40 > "$OUT/r4_texts.txt" 2>&1
cat "$OUT/r4_texts.txt"
adb shell input keyevent 4; sleep 2
# try a theme change from the floating control's sheet if it is open
tap_frac 975 175; sleep 2; shot r5_float_again
tap_frac 500 780; sleep 3; shot r6_after_pick
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -nE "FATAL EXCEPTION|AndroidRuntime: Process|Caused by" "$OUT/logcat_all.txt" | head -20 > "$OUT/fatal.txt" 2>&1
cat "$OUT/fatal.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
