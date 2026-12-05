#!/bin/bash
# Branding proof take 2: all three branding surfaces of one build, then the piece-set list.
#   1. home screen at dock size - the launcher icon
#   2. English drawer - ammar.chess with the violet span, About/Feedback gone, header logo
#   3. Arabic drawer - same header, Arabic rows
#   4. Settings > Board & pieces > Board Themes dialog - the piece-set list, celtic or not
# Every expected result is asserted. A run that proves nothing exits non-zero on purpose: the
# workflow no longer swallows this script's exit code.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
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
# tap the first node whose text or content-desc matches the python regex in $1
tap_re() {
  uidump tap_tmp
  local xy
  xy=$(python3 - "$OUT/tap_tmp.xml" "$1" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
pat=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t); d=re.search(r' content-desc="([^"]*)"',t)
    lab=((tx.group(1) if tx else '')+' '+(d.group(1) if d else '')).strip()
    if lab and re.search(pat,lab):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
print('NOMATCH'); sys.exit(3)
PY
)
  echo "tap_re $1 -> $xy"
  case "$xy" in NOMATCH*|"") return 1;; esac
  set -- $xy; adb shell input tap "$1" "$2"; return 0
}
tap_id() {
  uidump "id_$2"
  local b
  b=$(grep -o "resource-id=\"$PKG:id/$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/id_$2.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then local id="$1"; set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped id $id"; return 0; fi
  echo "no id $1"; return 1
}
expect_text() { if grep -qF "$2" "$OUT/$1_texts.txt"; then echo "ok: $2 in $1"; else fail "$2 missing from $1"; fi; }
expect_absent() { if grep -qF "$2" "$OUT/$1_texts.txt"; then fail "$2 still present in $1"; else echo "ok: $2 absent from $1"; fi; }

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_re "CONTINUE|Continue|NEXT|Next|START|SKIP|Skip|متابعة|تخطي" || adb shell input keyevent 66
  sleep 5
done
# clean start so the drawer button and the launcher are where we expect them
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18

# 1. home screen: the launcher icon at dock size
adb shell input keyevent 3; sleep 4; shot b0_launcher
adb shell input keyevent 4; sleep 2
# 2. English drawer
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 6
tap_id btnOpenLeftMenu b1; sleep 3; shot b1_drawer_en; texts b1
expect_text b1 "ammar.chess"
expect_absent b1 "Feedback"
expect_absent b1 "About"
expect_text b1 "Online"
expect_text b1 "Live Chess"
adb shell input keyevent 4; sleep 2

# 3. Arabic drawer
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
tap_id btnOpenLeftMenu b3 || { adb shell input keyevent 4; sleep 2; tap_id btnOpenLeftMenu b3b; }
sleep 3; shot b3_drawer_ar; texts b3
expect_text b3 "ammar.chess"
expect_text b3 "الأونلاين"
expect_text b3 "اللايف تشيس"

# 4. piece-set list: Settings > Board & pieces > Board Themes dialog
# the drawer is still open here: nav_settings is a drawer row, so it is tapped as it is
if ! tap_id nav_settings b4; then
  adb shell input keyevent 4; sleep 2
  tap_id btnOpenLeftMenu b4b; sleep 3
  tap_id nav_settings b4c || fail "could not reach Settings from the drawer"
fi
sleep 4; shot b4_settings; texts b4
tap_re "الرقعة والقطع|Board & pieces" || { for i in 1 2 3; do adb shell input swipe 540 700 540 2000 300; sleep 2; done; texts b4top; tap_re "الرقعة والقطع|Board & pieces" || fail "could not open Board & pieces"; }
sleep 4; shot b5_pieces; texts b5
# the page opens scrolled; go to the very top where the Board Themes row lives
for i in 1 2 3 4 5; do adb shell input swipe 540 700 540 2000 300; sleep 2; done
texts b6_top; shot b6_top
if ! tap_re "سمات الرقعة|Board Themes"; then
  fail "Board Themes row not found in the Board & pieces page"
else
  sleep 4; shot b7_themes_dialog; texts b7
  expect_text b7 "اختر طقم القطع"
  if grep -qi 'celtic' "$OUT/b7_texts.txt"; then echo "celtic IS in the piece list"; else echo "celtic NOT in the piece list"; fi
  # the piece cards may sit below the fold of the dialog: scroll the dialog and shoot again
  for i in 1 2 3; do adb shell input swipe 540 1700 540 900 400; sleep 2; shot "b8_dialog_scroll$i"; texts "b8_dialog_scroll$i"; done
  if grep -qi 'celtic' "$OUT"/b8_dialog_scroll*_texts.txt; then echo "celtic found after scrolling"; fi
fi

adb shell input keyevent 4; sleep 2
adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisDrawer|ChessisOnline" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
grep -nE "FATAL EXCEPTION" "$OUT/logcat_all.txt" | head -5 > "$OUT/fatal.txt" 2>&1
for f in b0_launcher b1_drawer_en b3_drawer_ar b4_settings b5_pieces b6_top; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing or empty"
done
grep -q "ammar.chess" "$OUT/our_logs.txt" || fail "no branded header line in our logs"
head -30 "$OUT/our_logs.txt"; echo "--- fatal ---"; cat "$OUT/fatal.txt"; echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
