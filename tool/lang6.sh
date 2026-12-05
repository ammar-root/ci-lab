#!/bin/bash
# Language proof take 3: open the drawer with the app's own menu button (id btnOpenLeftMenu),
# not an edge swipe. English open + real relaunch, Arabic open + real relaunch, pids logged.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
pidnow() { adb shell pidof "$PKG" 2>/dev/null | tr -d '\r'; }
tap_text() {
  uidump tap_tmp
  local b
  b=$(grep -o "text=\"$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/tap_tmp.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped text $1"; return 0; fi
  return 1
}
tap_id() {
  uidump "id_$2"
  local b
  b=$(grep -o "resource-id=\"$PKG:id/$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/id_$2.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped id $1"; return 0; fi
  echo "no id $1"; return 1
}
open_drawer() {
  for attempt in 1 2 3; do
    if tap_id btnOpenLeftMenu "open$attempt"; then sleep 3; return 0; fi
    # leave whatever screen we are on and try again
    tap_id ivClose "close$attempt" || adb shell input keyevent 4
    sleep 2
  done
  return 1
}
reopen() { adb shell am force-stop "$PKG"; sleep 3; adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 20; }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "START TRAINING" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 5
done
shot o_done
echo "pid first: $(pidnow)" > "$OUT/pids.txt"
open_drawer; shot en_open1; uidump en1; echo "pid en_open1: $(pidnow)" >> "$OUT/pids.txt"
adb shell input keyevent 4; sleep 2
reopen; echo "pid en_reopen: $(pidnow)" >> "$OUT/pids.txt"
open_drawer; shot en_open2; uidump en2
adb shell input keyevent 4; sleep 2
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/log_en.txt" 2>&1
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1; cat "$OUT/locale.log"
reopen; echo "pid ar_reopen1: $(pidnow)" >> "$OUT/pids.txt"
open_drawer; shot ar_open1; uidump ar1
adb shell input keyevent 4; sleep 2
reopen; echo "pid ar_reopen2: $(pidnow)" >> "$OUT/pids.txt"
open_drawer; shot ar_open2; uidump ar2
# tap the online row
B=$(grep -o 'text="[^"]*الأونلاين[^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/ar2.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
if [ -n "$B" ]; then set -- $B; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 6; shot tap_online; fi
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed_after_row.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisOnline|ChessisDrawer" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
cat "$OUT/pids.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
