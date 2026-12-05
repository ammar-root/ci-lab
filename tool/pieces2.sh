#!/bin/bash
# Lichess piece-set proof: the piece list in the Board Themes dialog, scrolled to a Lichess set,
# that set chosen, a board colour chosen, and the board rendered with them. Fails the job if the
# dialog does not open, if no Lichess set is found in the list, or if the app crashes.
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
x=open(sys.argv[1],encoding='utf-8',errors='replace').read().replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:60],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }
tap_re() {
  uidump tap_tmp
  local xy
  xy=$(python3 - "$OUT/tap_tmp.xml" "$1" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read().replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"')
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
  local id="$1" b
  b=$(grep -o "resource-id=\"$PKG:id/$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/id_$2.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped id $id"; return 0; fi
  echo "no id $id"; return 1
}
expect_text() { if grep -qF "$2" "$OUT/$1_texts.txt"; then echo "ok: $2 in $1"; else fail "$2 missing from $1"; fi; }

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  tap_re "CONTINUE|Continue|NEXT|Next|START|SKIP|Skip|متابعة|تخطي" || adb shell input keyevent 66
  sleep 5
done
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18

# Settings, with the drawer open, then Board & pieces, then the Board Themes dialog
# open the drawer and wait for the rows: the nav view appears a second or two after resume,
# and uiautomator dump costs about two seconds, so dump before tapping instead of guessing
for attempt in 1 2 3; do
  tap_id btnOpenLeftMenu "p1_$attempt"; sleep 3; texts "p1_$attempt"
  if tap_id nav_settings "p2_$attempt"; then break; fi
  adb shell input keyevent 4; sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 8
done
sleep 4; texts p2
grep -q "الإعدادات\|Settings" "$OUT/p2_texts.txt" || fail "settings screen did not open"
tap_re "الرقعة والقطع|Board & pieces|Board &amp; pieces" || { for i in 1 2 3; do adb shell input swipe 540 700 540 2000 300; sleep 2; done; tap_re "الرقعة والقطع|Board & pieces|Board &amp; pieces" || fail "could not open Board & pieces"; }
sleep 4
for i in 1 2 3 4 5; do adb shell input swipe 540 700 540 2000 300; sleep 2; done
texts p3
if ! tap_re "سمات الرقعة|Board Themes"; then
  fail "Board Themes row not found"
else
  sleep 4; shot p4_dialog; texts p4
  expect_text p4 "اختر طقم القطع"
  # the piece row is a horizontal scroller: walk it to the right until a Lichess set shows up
  FOUND=""
  for i in $(seq 1 8); do
    if grep -qiE 'celtic|maestro|anarcandy|staunty|spatial|rhosgfx' "$OUT/p4_texts.txt"; then FOUND=$(grep -oiE 'celtic|maestro|anarcandy|staunty|spatial|rhosgfx' "$OUT/p4_texts.txt" | head -1); break; fi
    adb shell input swipe 950 1890 200 1890 300; sleep 2
    shot "p5_piece_scroll$i"; texts "p5_piece_scroll$i"
    cp "$OUT/p5_piece_scroll${i}_texts.txt" "$OUT/p4_texts.txt"
  done
  if [ -z "$FOUND" ]; then fail "no Lichess set found in the piece list"; else echo "Lichess set in the list: $FOUND"; fi
  if [ -n "$FOUND" ]; then
    tap_re "$FOUND" || fail "could not tap the set card $FOUND"
    sleep 3; shot p6_set_chosen; texts p6
    # a board colour too, so the board is shown in a Lichess set and a colour
    tap_re "^(wood|green|orange|default)$" || echo "no board colour card tapped"
    sleep 2; shot p7_colour; texts p7
    tap_id ivClose p8 || adb shell input keyevent 4
    sleep 4; shot p9_board; texts p9
  fi
fi

adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisDrawer|ChessisOnline" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
for f in p4_dialog p9_board; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing or empty"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
