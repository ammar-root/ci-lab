#!/bin/bash
# Branding proof: drawer header ammar.chess with the purple span, About/Feedback gone with our
# two rows in their place, launcher icon and label, English and Arabic; then the piece-set list.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"; stat -c '%s' "$APK" > "$OUT/apk_bytes.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell cmd overlay enable --user 0 com.android.internal.systemui.navbar.threebutton > /dev/null 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
texts() { uidump "$1"; python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:60],'|',m.group(2))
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
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 5
done
# clean start so the drawer button is where we expect it
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
shot b0_home
tap_id btnOpenLeftMenu b1; sleep 3; shot b1_drawer_en; texts b1
adb shell input keyevent 4; sleep 2
# launcher: icon and label
adb shell input keyevent 3; sleep 3; shot b2_launcher
adb shell input keyevent 4; sleep 2
# Arabic
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
tap_id btnOpenLeftMenu b3 || { adb shell input keyevent 4; sleep 2; tap_id btnOpenLeftMenu b3b; }
sleep 3; shot b3_drawer_ar; texts b3
# piece set list: Settings -> the piece row
tap_id nav_settings b4; sleep 4; shot b4_settings; texts b4
B=$(grep -iE 'الرقعة والقطع|Board and pieces|piece' "$OUT/b4_texts.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
echo "piece row bounds: $B"
if [ -n "$B" ]; then set -- $B; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 4; shot b5_pieces; texts b5; fi
for i in 1 2 3 4 5 6; do
  if grep -qi 'celtic' "$OUT/b5_texts.txt"; then echo "celtic visible at scroll $i"; break; fi
  adb shell input swipe 540 1900 540 1000 400; sleep 2; shot "b6_scroll$i"; texts b6_scroll$i
  cp "$OUT/b6_scroll${i}_texts.txt" "$OUT/b5_texts.txt"
done
shot b7_list
C=$(grep -i 'celtic' "$OUT/b5_texts.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
if [ -n "$C" ]; then set -- $C; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 3; shot b8_picked; fi
adb shell input keyevent 4; sleep 2
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisDrawer|ChessisOnline" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
grep -nE "FATAL EXCEPTION" "$OUT/logcat_all.txt" | head -5 > "$OUT/fatal.txt" 2>&1
cat "$OUT/our_logs.txt" | head -30; echo "--- fatal ---"; cat "$OUT/fatal.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
