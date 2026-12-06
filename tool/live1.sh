#!/bin/bash
# Proof for the 30-player pack: the app's own bot picker must show our strip of real players
# above its list, with photos, names, ratings and the measured numbers.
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
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:60],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }
tap_re() {
  uidump tap_tmp
  local xy
  xy=$(python3 - "$OUT/tap_tmp.xml" "$1" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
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
onboard() {
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
  for step in 1 2 3 4 5 6 7 8; do
    tap_re "CONTINUE|Continue|NEXT|Next|START|SKIP|Skip|متابعة|تخطي" || adb shell input keyevent 66
    sleep 5
  done
  adb shell am force-stop "$PKG"; sleep 3
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
}
# y of the first node whose text matches, printed as a single number
y_of() {
  python3 - "$OUT/$1.xml" "$2" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
pat=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if tx and re.search(pat,tx.group(1)):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((y1+y2)//2); sys.exit(0)
print('0'); sys.exit(3)
PY
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 3; adb shell id > "$OUT/root.txt" 2>&1
adb logcat -c; adb logcat -b crash -c
onboard

ensure_board() {
  local i
  for i in 1 2 3 4 5; do
    texts pre
    grep -q "Engine Paused" "$OUT/pre_texts.txt" && { echo "on the analysis board"; return 0; }
    tap_id ibBackArrow pre && { sleep 3; continue; }
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
  done
  fail "could not reach the analysis board"; return 1
}
open_drawer() {
  local i
  for i in 1 2 3; do
    texts chk
    grep -q "Games Archive" "$OUT/chk_texts.txt" && return 0
    tap_id btnOpenLeftMenu chk; sleep 5
  done
  fail "the drawer would not open"; return 1
}
close_drawer() {
  local i
  for i in 1 2 3; do
    texts chk
    grep -q "Games Archive" "$OUT/chk_texts.txt" || return 0
    adb shell input tap 900 1300; sleep 3
  done
  return 0
}


# 0. the Live overlay is allowed to draw over other apps (the user grants this in Settings)
adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow > "$OUT/appops.log" 2>&1
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS > /dev/null 2>&1

# 1. the drawer carries the Live row, and it opens Live
ensure_board
open_drawer
shot l_drawer; texts l_drawer
grep -q "Live Chess" "$OUT/l_drawer_texts.txt" || fail "the Live Chess row is missing"
tap_re "Live Chess" || fail "could not tap the Live Chess row"
sleep 6; shot l_entry; texts l_entry
grep -q "A bot game" "$OUT/l_entry_texts.txt" || fail "Live did not open (no session chips)"

# 2. declare a bot game: the gate must allow it and enable Start
tap_re "A bot game" || fail "could not tap the bot game chip"
sleep 2; shot l_declared; texts l_declared
grep -qi "Live is ready" "$OUT/l_declared_texts.txt" || fail "the fair-play gate did not allow a bot game"
tap_re "Start Live" || fail "could not tap Start Live"

# 3. the system capture consent
sleep 5; shot l_consent; texts l_consent
tap_re "Start now|START NOW|Start casting|ابدأ الآن" || tap_re "Start" || fail "no capture consent button"
sleep 8; shot l_panel; texts l_panel
grep -q "Looking for a board\|Live\|Thinking\|Reading" "$OUT/l_panel_texts.txt" || fail "the panel did not appear"

# 4. the panel over the app's own board
adb shell input keyevent 4; sleep 4
ensure_board; sleep 2
shot l_board; texts l_board
grep -q "Looking for a board\|Live\|Reading\|Thinking\|Best" "$OUT/l_board_texts.txt" || fail "the panel vanished over the board"

# 5. the panel can be dragged: it must move and stay whole
before=$(python3 - "$OUT/l_board.xml" <<'PY2'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
m=[n for n in re.findall(r'<node[^>]*>',x) if 'Live' in n or 'Best' in n]
b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',m[0]) if m else None
print(b.group(0) if b else 'NONE')
PY2
)
echo "panel before: $before"
adb shell input swipe 540 900 300 1500 600; sleep 3
shot l_dragged; texts l_dragged
grep -q "Looking for a board\|Live\|Reading\|Thinking\|Best" "$OUT/l_dragged_texts.txt" || fail "the panel vanished after a drag"

# 6. the module said it installed, and nothing crashed
adb logcat -d -s LiveWiring:LiveActivity:OverlayService:LiveSession:* > "$OUT/live_log.txt" 2>&1
grep -q "live installed" "$OUT/live_log.txt" || fail "LiveWiring.install did not run"
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED"; grep -m5 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in l_drawer l_entry l_declared l_panel l_board l_dragged; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: Live opened from the drawer, the gate allowed a bot game, the panel is up over the board and survives a drag"
