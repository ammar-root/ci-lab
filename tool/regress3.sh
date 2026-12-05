#!/bin/bash
# Regression take 3: the app's own Play Chess controls, driven by resource-id.
# Open the drawer with the app's own menu button, open Play Chess, then screenshot what
# each board control does: top-right icon, engine control, more options, and View settings
# (where the board theme picker lives) with a theme change and the board after it.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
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
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 5
done
shot a0_home
tap_id btnOpenLeftMenu a1 || { adb shell input keyevent 4; sleep 1; tap_id btnOpenLeftMenu a1b; }
sleep 3; shot a1_drawer; texts a1
tap_id nav_play_game a2; sleep 7; shot a2_play; texts a2
# top-right icon on the board
tap_id ivShowCommentBubble a3; sleep 4; shot a3_topright; texts a3; adb shell input keyevent 4; sleep 2
# the engine control floating at the right of the board
tap_id ivPlayEngine a4; sleep 7; shot a4_engine; texts a4
# bottom-right more options
tap_id ibMoreOptions a5; sleep 4; shot a5_more; texts a5
# View settings inside that sheet, then a board theme change
if grep -qi 'View settings' "$OUT/a5_texts.txt"; then
  B=$(grep -i 'View settings' "$OUT/a5_texts.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
  set -- $B; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 4; shot a6_settings; texts a6
  # pick the second entry in the settings list as a theme/board change
  L=$(sed -n '2p' "$OUT/a6_texts.txt")
  B2=$(echo "$L" | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
  if [ -n "$B2" ]; then set -- $B2; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 5; shot a7_after_pick; texts a7; fi
fi
adb shell input keyevent 4; sleep 2; shot a8_back
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -nE "FATAL EXCEPTION" "$OUT/logcat_all.txt" | head -10 > "$OUT/fatal.txt" 2>&1
cat "$OUT/resumed.txt"; echo "--- fatal ---"; cat "$OUT/fatal.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
