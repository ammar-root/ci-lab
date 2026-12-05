#!/bin/bash
# Regression, take 2: drive the app's own Play Chess screen by resource-id and screenshot what
# each of its board controls does (top-right icon, engine controls, more options).
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell cmd overlay enable --user 0 com.android.internal.systemui.navbar.threebutton > "$OUT/navmode.log" 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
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
adb shell input swipe 3 1200 700 1200 400; sleep 3; shot g0_drawer
tap_id nav_play_game g1; sleep 6; shot g1_play; uidump g1
# every clickable control on the play screen, with its id and bounds
python3 - <<'PY' > "$OUT/g1_clickables.txt" 2>&1
import re
x=open('out/g1.xml',encoding='utf-8',errors='replace').read()
for m in re.finditer(r'<node[^>]*clickable="true"[^>]*>',x):
    s=m.group(0)
    cls=re.search(r'class="([^"]*)"',s); b=re.search(r'bounds="([^"]*)"',s)
    rid=re.search(r'resource-id="([^"]*)"',s); d=re.search(r'content-desc="([^"]*)"',s)
    t=re.search(r' text="([^"]*)"',s)
    print((rid.group(1) if rid else '-'), b.group(1) if b else '-', (t.group(1) if t else '')[:24], (d.group(1) if d else '')[:24], cls.group(1).split('.')[-1] if cls else '')
PY
cat "$OUT/g1_clickables.txt"
# the top-right icon
tap_id ivShowCommentBubble g2; sleep 4; shot g2_comment; uidump g2; adb shell input keyevent 4; sleep 2
# the engine controls floating at the right of the board
tap_id ivPlayEngine g3; sleep 6; shot g3_engine; uidump g3
# the more options control in the bottom bar
tap_id ibMoreOptions g4; sleep 4; shot g4_more; uidump g4
python3 - <<'PY' > "$OUT/g4_texts.txt" 2>&1
import re
x=open('out/g4.xml',encoding='utf-8',errors='replace').read()
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:40], m.group(2))
PY
cat "$OUT/g4_texts.txt"
# if a sheet opened, pick its second entry and screenshot the board afterwards
L=$(grep -c . "$OUT/g4_texts.txt")
if [ "$L" -gt 2 ]; then
  L2=$(sed -n '2p' "$OUT/g4_texts.txt")
  B=$(echo "$L2" | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
  set -- $B; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); sleep 5; shot g5_after_pick
fi
adb shell input keyevent 4; sleep 2; shot g6_back
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -nE "FATAL EXCEPTION|chessis.*AndroidRuntime" "$OUT/logcat_all.txt" | head -20 > "$OUT/fatal.txt" 2>&1
cat "$OUT/resumed.txt"; echo "--- fatal ---"; cat "$OUT/fatal.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"
