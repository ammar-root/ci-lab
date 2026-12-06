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

# 1. drawer -> Play Chess -> the play setup dialog
ensure_board
open_drawer
tap_re "Play Chess" || fail "no Play Chess row in the drawer"
sleep 8; shot play_setup; texts play_setup

# 2. the "All Bots" button sits inside the dialog's scroll view: scroll to it, then tap it
found=0
for i in 1 2 3 4 5 6; do
  if grep -q "All Bots" "$OUT/play_setup_texts.txt"; then found=1; break; fi
  adb shell input swipe 540 1500 540 800 400; sleep 2
  texts play_setup
done
[ "$found" = "1" ] || fail "the play setup dialog never showed an All Bots button"
tap_re "All Bots" || fail "could not tap All Bots"
sleep 6; shot picker; texts picker; sleep 3; shot picker_settled

# 3. the app's own picker is open
grep -q "Choose a bot" "$OUT/picker_texts.txt" || fail "the bot picker dialog did not open"

# 4. our strip is in it, with the players
grep -q "Real players" "$OUT/picker_texts.txt" || fail "our player strip is not in the picker"
seen=0
for n in Carlsen Kasparov Caruana Aronian Wesley Anand Kramnik Nakamura; do
  grep -q "$n" "$OUT/picker_texts.txt" && seen=$((seen+1))
done
echo "visible player names: $seen"
[ "$seen" -ge 3 ] || fail "fewer than three of our players are visible in the picker"
grep -q "agg " "$OUT/picker_texts.txt" || fail "the metrics line is missing from the cards"

# 4b. the ordinary bots must fill the dialog again, as they did before the strip
bw=$(python3 - "$OUT/picker.xml" <<'PY2'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&')
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if tx and tx.group(1).startswith('Kanya'):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print(x2-x1); sys.exit(0)
print('0')
PY2
)
echo "ordinary bot card width: $bw px"
[ "$bw" -ge 200 ] || fail "the ordinary bots no longer fill the dialog width (card $bw px)"

# 5. scroll the strip and prove the rest of the pack is there
strip_y=$(y_of picker "Real players")
echo "strip y = $strip_y"
if [ "$strip_y" != "0" ]; then
  for i in 1 2 3 4; do adb shell input swipe 950 $((strip_y + 150)) 150 $((strip_y + 150)) 350; sleep 1; done
  sleep 2; shot picker_scrolled; texts picker_scrolled
  more=0
  for n in Nakamura Liren Topalov Firouzja Giri Nepomniachtchi Ivanchuk Anand Kramnik So Hou Humpy Kosteniuk Krush Finegold Cramling Naroditsky Rozman Tal Fischer Karpov Petrosian Spassky; do
    grep -q "$n" "$OUT/picker_scrolled_texts.txt" && more=$((more+1))
  done
  echo "further names after scrolling: $more"
  [ "$more" -ge 3 ] || fail "the strip did not scroll through to the rest of the pack"
else
  fail "could not locate the strip to scroll it"
fi

# 6. one card opens the player's numbers
tap_re "(?i)carlsen|kasparov|caruana|nakamura|liren|topalov|firouzja" || fail "no player card to tap"
sleep 3; shot player_profile; texts player_profile
grep -q "Rating" "$OUT/player_profile_texts.txt" || fail "tapping a card did not open the player's numbers"

# 7. our code's log, and no crash anywhere
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -a "Players" "$OUT/logcat_all.txt" > "$OUT/players_log.txt" 2>&1
cat "$OUT/players_log.txt"
grep -q "strip added above the bot list" "$OUT/players_log.txt" || fail "our code never added the strip"
grep -q "could not hook the inflater" "$OUT/players_log.txt" && fail "the inflater hook failed"

adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in play_setup picker picker_scrolled player_profile; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
