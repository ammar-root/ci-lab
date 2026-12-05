#!/bin/bash
# Piece-set test: does the app's own picker list a set that exists only as assets/pieces/<name>.zip,
# and does the board render it? Screenshots: settings, the piece list, the list scrolled, the board.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"; stat -c '%s' "$APK" > "$OUT/apk_bytes.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell cmd overlay enable --user 0 com.android.internal.systemui.navbar.threebutton > "$OUT/navmode.log" 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
texts() { uidump "$1"; python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:48],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }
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
tap_bounds() { set -- $1; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 5
done
adb shell input swipe 3 1200 700 1200 400; sleep 3
tap_id nav_settings s1; sleep 4; shot s1_settings; texts s1
# the appearance / piece set row
B=$(grep -iE 'piece|set|appearance|theme' "$OUT/s1_texts.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
echo "row bounds: $B"
[ -n "$B" ] && tap_bounds "$B"; sleep 4; shot s2_pieces; texts s2
# look for the added set in the list; scroll if it is not on screen
for i in 1 2 3 4 5; do
  if grep -qi 'celtic' "$OUT/s2_texts.txt"; then echo "celtic visible at scroll $i"; break; fi
  adb shell input swipe 540 1900 540 900 400; sleep 2; shot "s3_scroll$i"; texts s3_scroll$i
  cp "$OUT/s3_scroll${i}_texts.txt" "$OUT/s2_texts.txt"
done
shot s4_list
C=$(grep -i 'celtic' "$OUT/s2_texts.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
echo "celtic bounds: $C"
if [ -n "$C" ]; then tap_bounds "$C"; sleep 3; shot s5_picked; fi
adb shell input keyevent 4; sleep 2
# the board with the picked set
adb shell input swipe 3 1200 700 1200 400; sleep 3
tap_id nav_play_game s6; sleep 6; shot s6_board
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -nE "FATAL EXCEPTION" "$OUT/logcat_all.txt" | head -10 > "$OUT/fatal.txt" 2>&1
grep -iE 'piece' "$OUT/logcat_all.txt" | head -20 > "$OUT/piece_logs.txt" 2>&1
cat "$OUT/resumed.txt"; echo "--- fatal ---"; cat "$OUT/fatal.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
