#!/bin/bash
# Language + font proof: the drawer rows in the app's own language, English then Arabic,
# each opened twice (open, close, reopen).
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell getprop ro.build.version.sdk > "$OUT/sdk_level.txt" 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
tap_text() {
  uidump tap_tmp
  local b
  b=$(grep -o "text=\"$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/tap_tmp.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped $b"; return 0; fi
  return 1
}
open_drawer() { adb shell input swipe 2 1200 700 1200 300; sleep 3; }
close_drawer() { adb shell input keyevent 4; sleep 2; }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
# onboarding
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 5
done
shot o_done
# English: open, close, reopen
open_drawer; shot en_open1; uidump en1
close_drawer; open_drawer; shot en_open2; uidump en2
close_drawer
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/log_en.txt" 2>&1
# Arabic: per-app locale, then relaunch
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
cat "$OUT/locale.log"
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s_ar.log" 2>&1; sleep 20
open_drawer; shot ar_open1; uidump ar1
close_drawer; open_drawer; shot ar_open2; uidump ar2
close_drawer
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/log_ar.txt" 2>&1
# what the two rows actually do when tapped (Arabic run)
open_drawer
uidump before_tap
grep -o 'text="[^"]*"' "$OUT/before_tap.xml" | head -30 > "$OUT/drawer_texts_ar.txt" 2>&1
B=$(grep -o 'text="[^"]*الأونلاين[^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/before_tap.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
if [ -n "$B" ]; then set -- $B; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 6; shot tap_online; fi
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed_after_row.txt" 2>&1
cat "$OUT/resumed_after_row.txt"
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisOnline|ChessisDrawer" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
cat "$OUT/our_logs.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
