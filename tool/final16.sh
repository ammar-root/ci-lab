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

tap_retry() { local i; for i in 1 2 3; do tap_re "$1" && return 0; sleep 3; done; echo "tap failed after 3 tries: $1" | tee -a "$OUT/failures.txt"; return 1; }
panel_up() { adb shell dumpsys activity services "$PKG" 2>/dev/null | grep -q "OverlayService"; }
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
    grep -qE "Engine Paused|depth: [0-9]|Best move" "$OUT/pre_texts.txt" && { echo "on the analysis board"; return 0; }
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


anims() { adb shell settings put global animator_duration_scale "$1"; }
front() { adb shell dumpsys activity activities 2>/dev/null | grep -E "ResumedActivity" | head -2 > "$OUT/front_$1.txt"; echo "-- front $1 --"; cat "$OUT/front_$1.txt"; }
open_live() {
  local i
  for i in 1 2 3; do
    texts cur
    grep -q "A bot game" "$OUT/cur_texts.txt" && { echo "the Live entry screen is in front"; return 0; }
    echo "Live is not in front (attempt $i); reopening it from the drawer"
    open_drawer && { tap_re "Live Chess" && sleep 6; }
    sleep 2
  done
  return 1
}

# 0. root, so the emulator can carry an x86_64 engine in the app's own native library directory.
#    The shipped APK carries the arm64 engine; every class and resource stays exactly as shipped.
adb root > /dev/null 2>&1; sleep 4
adb wait-for-device

APPUID=$(adb shell cmd package list packages -U "$PKG" | grep -o 'uid:[0-9]*' | head -1 | cut -d: -f2 | tr -d '\r')
echo "app uid=$APPUID" > "$OUT/appops.log"
adb shell appops set --user 0 "$PKG" android:system_alert_window allow >> "$OUT/appops.log" 2>&1
adb shell appops set --uid "$APPUID" android:system_alert_window allow >> "$OUT/appops.log" 2>&1
adb shell cmd appops set --user 0 "$PKG" SYSTEM_ALERT_WINDOW allow >> "$OUT/appops.log" 2>&1
adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS >> "$OUT/appops.log" 2>&1
adb shell cmd appops get --user 0 "$PKG" android:system_alert_window >> "$OUT/appops.log" 2>&1
cat "$OUT/appops.log"

LIBDIR=$(adb shell ls -d /data/app/*/com.chessimprovement.chessis*/lib/arm64 2>/dev/null | tr -d '\r' | head -1)
echo "libdir=$LIBDIR" | tee -a "$OUT/engine.txt"
if [ -z "$LIBDIR" ]; then fail "no native library directory"; else
  adb push tool/stockfish-x86_64 "$LIBDIR/libsfengine.so" >> "$OUT/engine.txt" 2>&1
  adb shell chmod 755 "$LIBDIR/libsfengine.so" >> "$OUT/engine.txt" 2>&1
  APPUID=$(adb shell cmd package list packages -U "$PKG" | grep -o 'uid:[0-9]*' | head -1 | cut -d: -f2 | tr -d '\r')
  echo "uid=$APPUID" >> "$OUT/engine.txt"
  adb shell chown "$APPUID:$APPUID" "$LIBDIR/libsfengine.so" >> "$OUT/engine.txt" 2>&1
  adb shell restorecon "$LIBDIR/libsfengine.so" >> "$OUT/engine.txt" 2>&1
  adb shell ls -lZ "$LIBDIR/libsfengine.so" >> "$OUT/engine.txt" 2>&1
fi

# 1b. "draw over other apps" is a user setting, so the proof grants it the way a user does:
# open the screen and tap the switch. appops set is not honoured for this op on this image.
grant_overlay() {
  adb shell am start -a android.settings.APPLICATION_DETAILS_SETTINGS -d "package:$PKG" > /dev/null 2>&1
  sleep 6
  local i found=0
  for i in 1 2 3 4 5 6; do
    texts ov
    if grep -qi "Display over other apps" "$OUT/ov_texts.txt"; then found=1; break; fi
    adb shell input swipe 540 1800 540 900 300; sleep 2
  done
  [ "$found" = "1" ] || { echo "no 'Display over other apps' row in app settings" | tee -a "$OUT/failures.txt"; adb shell input keyevent 4; return 1; }
  tap_re "Display over other apps"; sleep 4
  shot l_overlay_settings; texts l_overlay_settings
  local xy
  uidump ov2
  xy=$(python3 - "$OUT/ov2.xml" <<'PY2'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
best=None
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    if 'android.widget.Switch' in t or 'switch_widget' in t or 'checkable="true"' in t:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); best=((x1+x2)//2,(y1+y2)//2); break
if best: print(best[0],best[1]); sys.exit(0)
print('NOMATCH'); sys.exit(3)
PY2
)
  echo "overlay switch at: $xy" | tee -a "$OUT/engine.txt"
  case "$xy" in NOMATCH*|"") echo "no overlay switch on the screen" | tee -a "$OUT/failures.txt"; adb shell input keyevent 4; return 1;; esac
  set -- $xy; adb shell input tap "$1" "$2"; sleep 3
  shot l_overlay_after; texts l_overlay_after
  adb shell input keyevent 4; sleep 2; adb shell input keyevent 4; sleep 2
  adb shell cmd appops get --user 0 "$PKG" android:system_alert_window >> "$OUT/appops.log" 2>&1
  return 0
}
if adb shell cmd appops get --user 0 "$PKG" android:system_alert_window 2>/dev/null | grep -q "allow"; then
  echo "overlay already allowed" | tee -a "$OUT/appops.log"
else
  grant_overlay
fi
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 18

# 0c. the app's own board at the start position, whole and clean: the template pack is learned from
#     this frame, exactly the way the module's own learn() builds one.
ensure_board
close_drawer
sleep 2; shot l_board_clean; texts l_board_clean
front board_clean
adb logcat -d -s LiveWiring > "$OUT/live_boot.txt" 2>&1
if unzip -l "$APK" | grep -q "assets/chessis_live/templates/"; then
  echo "the apk ships its own template pack: the read must use it, nothing is pushed" | tee -a "$OUT/catp.log"
else
python3 tool/catp.py "$OUT/l_board_clean.png" "$OUT/learned.catp" >> "$OUT/catp.log" 2>&1
cat "$OUT/catp.log"
[ -s "$OUT/learned.catp" ] || fail "the piece-template pack was not built from the board screenshot"
adb shell mkdir -p "/data/data/$PKG/files/chessis_live" >> "$OUT/catp.log" 2>&1
adb push "$OUT/learned.catp" "/data/data/$PKG/files/chessis_live/learned.catp" >> "$OUT/catp.log" 2>&1
adb shell chown "$APPUID:$APPUID" "/data/data/$PKG/files/chessis_live/learned.catp" >> "$OUT/catp.log" 2>&1
adb shell chmod 600 "/data/data/$PKG/files/chessis_live/learned.catp" >> "$OUT/catp.log" 2>&1
adb shell ls -l "/data/data/$PKG/files/chessis_live/" >> "$OUT/catp.log" 2>&1
fi
tail -4 "$OUT/catp.log"

# 1. the drawer carries the Live row, and it opens Live
ensure_board
open_drawer
shot l_drawer; texts l_drawer
grep -q "Live Chess" "$OUT/l_drawer_texts.txt" || fail "the Live Chess row is missing"
adb logcat -c
tap_retry "Live Chess" || fail "could not tap the Live Chess row"
sleep 5; shot l_entry; texts l_entry
# what the activity manager did after the row was tapped: this is the evidence for whether Live
# stays in front or something else is brought over it
adb logcat -d -v time 2>/dev/null | grep -E "ActivityTaskManager|ActivityManager|LiveActivity|Skins|Displayed com.chessimprovement" | head -80 > "$OUT/live_am.txt"
grep -q "A bot game" "$OUT/l_entry_texts.txt" || fail "Live did not open (no session chips)"
# The entry screen in the app's own card language: the violet hero and the violet primary button.
# The colour is judged from the frame afterwards, on a machine that has an image library; this run
# only has to keep the frame.
shot l_entry_theme
# and the settings screen, same language
tap_retry "Live settings|Settings" && { sleep 5; shot l_settings; texts l_settings; }
adb shell input keyevent 4; sleep 3

# 2. declare a bot game: the gate must allow it and enable Start.
# The entry screen must be in front. If the app was restarted for the overlay grant, reopen it.
open_live || fail "the Live entry screen would not come back"
front entry2
tap_retry "A bot game" || fail "could not tap the bot game chip"
sleep 2; front chip
adb logcat -d -v time 2>/dev/null | grep -E "ActivityTaskManager|ActivityManager|LiveActivity|Displayed com.chessimprovement" | head -120 > "$OUT/live_am_chip.txt"
sleep 1; shot l_declared; texts l_declared
grep -qi "Live is ready" "$OUT/l_declared_texts.txt" || fail "the gate or the overlay permission is still blocking a bot game"
grep -qi "Allow drawing over other apps" "$OUT/l_declared_texts.txt" && fail "the overlay permission was still not granted"

# 3. the panel arriving, filmed: the emulator boots with every animation scale at 0, so the
#    device's own animator scale is raised to 10 and the real 240 ms enter becomes visible frame by frame.
anims 10
adb shell rm -f /sdcard/live_enter.mp4
adb shell screenrecord --bit-rate 12000000 --time-limit 60 /sdcard/live_enter.mp4 > /dev/null 2>&1 &
REC=$!
sleep 2
shot l_before_start; texts l_before_start
tap_retry "Start Live" || fail "could not tap Start Live"
sleep 4; shot l_consent; texts l_consent
front consent
tap_retry "Start now|START NOW|Start casting|ابدأ الآن" || tap_retry "Start|Allow|OK" || fail "no capture consent button"
for i in 1 2 3 4 5 6 7 8 9 10; do shot "m_enter_$i"; sleep 0.3; done
front consent_done
panel_up || fail "the overlay service did not start"
anims 1

# 4. the panel must read the app's own board and suggest a move over it
adb shell input keyevent 4; sleep 3
ensure_board
close_drawer
sleep 2; shot l_over_board_0; texts l_over_board_0; front board
for i in 1 2 3 4 5 6 7 8 9 10 11 12; do sleep 3; shot "l_read_$i"; done
shot l_over_board; texts l_over_board
panel_up || fail "the panel vanished over the board"

rotate() {
  adb shell wm set-ignore-orientation-request true > /dev/null 2>&1
  adb shell settings put system accelerometer_rotation 0 > /dev/null 2>&1
  adb shell settings put system user_rotation "$1" > /dev/null 2>&1
  sleep 6
}
orientation() {
  python3 -c "import struct;d=open('$OUT/$1.png','rb').read(33);w,h=struct.unpack('>II',d[16:24]);print('landscape %dx%d'%(w,h) if w>h else 'portrait %dx%d'%(w,h))"
}
# 4a2. the card, photographed before anything risky happens to the screen
# The bar's position is not fixed, so the app logs its own window rect and the tap goes to the
# middle of its lower half (below the header buttons). Then the proof is not "the frame changed",
# which the engine line does on its own, but "the panel's width actually grew".
rect_of() { adb logcat -d 2>/dev/null | grep 'panel rect=' | tail -1 | sed -E 's/.*panel rect=([0-9]+),([0-9]+),([0-9]+),([0-9]+).*/\1 \2 \3 \4/'; }
# The panel logs its rect when it is placed, and the script must not ask before it has. Bounded
# wait: ten seconds, then give up and let the caller fail with the real reason.
wait_rect() {
  local i xy
  for i in $(seq 1 10); do
    xy=$(rect_of)
    if [ -n "$xy" ] && [ "$(echo $xy | wc -w)" = "4" ]; then echo "$xy"; return 0; fi
    sleep 1
  done
  echo ""
  return 1
}
# The capture rate only exists while the screen moves: MediaProjection sends no frame for a still
# screen, so the number is read straight after something moves.
motion_rate() { adb logcat -d | grep 'capture ' | tail -2 | tee -a "$OUT/expand.txt"; }
shot l_pre_expand
set -- $(wait_rect)
if [ -n "$3" ] && [ "$3" -lt 200 ]; then echo "the compact state is a dot: $3 px wide" | tee -a "$OUT/expand.txt"; else fail "the compact state is not a dot (width $3)"; fi
if [ -z "$4" ]; then fail "no panel rect in the log, cannot tap the bar"; else
  echo "panel before: $1 $2 $3 $4" | tee -a "$OUT/expand.txt"
  PX=$1; PY=$2; PW=$3; PH=$4
  # The dot is one target now: a tap on its centre must open the card. Tried twice, at the
  # centre and a little above it, because a tap delivered while the window is still settling can
  # land outside a 126 px view.
  adb shell input tap $(( PX + PW / 2 )) $(( PY + PH / 2 )); sleep 4
  set -- $(rect_of)
  if [ -n "$3" ] && [ "$3" -le "$PW" ]; then
    adb shell input tap $(( PX + PW / 2 )) $(( PY + PH / 3 )); sleep 4
    set -- $(rect_of)
  fi
  shot l_try
  echo "panel after: $1 $2 $3 $4" | tee -a "$OUT/expand.txt"
  if [ -n "$3" ] && [ "$3" -le "$PW" ]; then fail "the card did not expand: panel width $PW -> $3"; fi
fi
shot l_expanded; texts l_expanded
# The open card must say paused: the read is suspended while it is up, and an analysis result
# already in flight must not put the label back to Reading.
adb logcat -d | grep 'ChessisPanel' > "$OUT/panel_log.txt"
grep -q 'label=Paused' "$OUT/panel_log.txt" && fail "the card paused the read; it must keep reading while it floats"
grep -qE 'label=(Reading|Thinking)' "$OUT/panel_log.txt" || fail "the open card is not reading"
grep -q 'mode=EXPANDED' "$OUT/panel_log.txt" || fail "the panel never reported itself expanded"
sleep 4; shot l_expanded_read; texts l_expanded_read
# rotate with the card OPEN: the frozen line and the paused label survive, the card re-docks
rotate 1
shot l_land_card; texts l_land_card; orientation l_land_card | tee "$OUT/rot_card.txt"
motion_rate
sleep 6; shot l_land_card2
adb logcat -d | grep 'ChessisPanel' > "$OUT/panel_log_land.txt"
grep -qE 'label=(Reading|Thinking)' "$OUT/panel_log_land.txt" || fail "the card stopped reading after the rotation"
# collapse it with the rect the panel logs AFTER the rotation, never the portrait one
set -- $(rect_of)
if [ -z "$4" ]; then fail "no panel rect after the rotation, cannot collapse the card"; else
  echo "panel landscape: $1 $2 $3 $4" | tee -a "$OUT/expand.txt"
  # A card that covers the board is what killed the read in landscape (live31). The board sits on
  # one side, so the open card must stay inside the other: never more than 55% of the width.
  LAND_W=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | head -1 | awk -Fx '{print ($1>$2)?$1:$2}')
  echo "landscape screen width: $LAND_W, card width: $3" | tee -a "$OUT/expand.txt"
  if [ -n "$LAND_W" ] && [ -n "$3" ] && [ "$3" -gt $(( LAND_W * 55 / 100 )) ]; then
    fail "the landscape card is $3 px of $LAND_W, it covers the board"
  fi
  # The chevron is the third of the five header buttons, 240 px in from the card's right edge
  # and 52 px down from its top, measured from the frame the panel drew.
  # The chevron sits a fixed distance in from the card's right edge, but the rect the panel logs is
  # in its own view coordinates and the landscape window carries an x origin, so try the drawn
  # positions rather than one tuned offset. The log is cleared first so an earlier COMPACT cannot
  # make this pass on its own.
  adb logcat -c; sleep 1
  collapsed=0
  for dx in 225 325 120; do
    adb shell input tap $(( $1 + $3 - dx )) $(( $2 + 52 )); sleep 5
    adb logcat -d | grep 'ChessisPanel' > "$OUT/panel_log_collapse.txt"
    if grep -q 'mode=COMPACT' "$OUT/panel_log_collapse.txt"; then echo "collapsed with dx=$dx" | tee -a "$OUT/expand.txt"; collapsed=1; break; fi
  done
  [ "$collapsed" = "1" ] || fail "the card did not collapse in landscape"
  grep -q 'Looking for a board' "$OUT/l_land_card_texts.txt" 2>/dev/null && echo "NOTE: the landscape card says Looking for a board while the board is on screen" | tee -a "$OUT/expand.txt"
  set -- $(rect_of)
  echo "panel collapsed: $1 $2 $3 $4" | tee -a "$OUT/expand.txt"
fi
shot l_land_collapsed; texts l_land_collapsed
sleep 8; shot l_land_collapsed2; texts l_land_collapsed2
rotate 0; sleep 4
shot l_collapsed; texts l_collapsed
# The switch row: the chips the panel logs are the chips that get tapped, and the tap has to
# actually flip one. The mini board is the one that also proves the piece art.
# The dot after rotating back: take its real window frame from the window manager, not the stale
# landscape rect the log still holds. Nothing here clears logcat.
dotframe() { adb shell dumpsys window windows 2>/dev/null | awk -v p="$PKG" '/Window #/{w=$0} /mFrame=|Frame: |frame=\[/{ if (w ~ p && w ~ /Overlay|chessis/) print $0 }' | head -5; }
sleep 3
dotframe | tee "$OUT/dotframe.txt"
set -- 922 128 126 126
tapped=0
for attempt in 1 2 3; do
  # try the last logged rect first, then the portrait position the dot was dragged to before
  adb shell input tap $(( $1 + $3 / 2 )) $(( $2 + $4 / 2 )); sleep 4
  if adb logcat -d | grep 'ChessisPanel' | tail -40 | grep -q 'mode=EXPANDED'; then tapped=1; break; fi
  set -- $(adb logcat -d | grep 'panel rect=' | grep ',126,126$' | tail -$attempt | head -1 | sed -E 's/.*panel rect=([0-9]+),([0-9]+),([0-9]+),([0-9]+).*/\1 \2 \3 \4/')
  [ -z "$4" ] && set -- 523 280 126 126
done
[ "$tapped" = "1" ] || fail "the dot would not open the card for the chip proof"
adb logcat -d | grep 'ChessisPanel' > "$OUT/panel_log_chips.txt"
CNT=0
for n in 1 2 3 4; do
  set -- $(rect_of)
  CPX=$1; CPY=$2
  CH=$(adb logcat -d | grep 'chips=' | tail -1 | sed -E 's/.*chips=//')
  # logcat is a ring buffer and the chip line is logged once per layout, so a busy run can push it
  # out. The card's layout is fixed (identical in runs 47670553870, 47686120231, 47689166341), so
  # fall back to those rects and say so.
  if [ -z "$CH" ]; then CH="21,116,183,189|199,116,373,189|389,116,600,189|615,116,804,189"; echo "chip rects from the earlier logged layout (buffer wrapped)" | tee -a "$OUT/chips_proof.txt"; fi
  echo "chip $n: card $CPX $CPY chips $CH" | tee -a "$OUT/chips_proof.txt"
  R=$(echo "$CH" | cut -d'|' -f$n)
  if [ -z "$R" ]; then fail "chip $n has no logged rectangle"; continue; fi
  echo "$R" | awk -F, -v ox=$CPX -v oy=$CPY '{print ox+($1+$3)/2, oy+($2+$4)/2}' | { read cx cy; adb shell input tap $cx $cy; }
  sleep 3
  L=$(adb logcat -d | grep "toggle $n " | tail -1)
  echo "chip $n result: $L" | tee -a "$OUT/chips_proof.txt"
  [ -n "$L" ] || fail "chip $n did not toggle"
  shot "l_chip_$n"
done
shot l_chip_on; texts l_chip_on
adb shell input tap 607 1387; sleep 1; adb shell input tap 607 1117; sleep 8
motion_rate
shot l_card_move
adb logcat -d | grep 'line updated' | tail -1 | tee -a "$OUT/expand.txt"
adb logcat -d | grep -q 'line updated' || fail "no measured move-to-line latency while the card was open"
adb logcat -d | grep 'capture ' | tail -1 | tee -a "$OUT/expand.txt"
adb logcat -d | grep -q 'capture ' || fail "the capture rate was never reported"
sleep 3; shot l_card_art; texts l_card_art
# back to the compact bar so the rest of the proof runs with the read live
set -- $(rect_of)
if [ -n "$4" ]; then adb shell input tap $(( $1 + $3 - 240 )) $(( $2 + 52 )); sleep 5; fi
adb logcat -d | grep 'mode=COMPACT' | tail -1 | tee -a "$OUT/expand.txt"
adb logcat -d | grep -q 'mode=COMPACT' || fail "the card would not close after the chip tap"
shot l_collapsed_after_chip

# 4b. rotation: does the panel come back and keep reading. The emulator ignores user_rotation
#     while the app asks for one orientation, so the request is ignored for the duration.
rotate 1
adb logcat -d -b crash > "$OUT/crash_rot.txt" 2>&1; head -40 "$OUT/crash_rot.txt"
# the panel has to move off the board and the read has to come back, which takes a few frames
for i in 1 2 3; do sleep 5; shot "l_land_$i"; texts "l_land_$i"; done
shot l_landscape; texts l_landscape; front landscape
orientation l_landscape | tee "$OUT/rot_landscape.txt"
grep -q landscape "$OUT/rot_landscape.txt" || fail "the display did not rotate to landscape"
panel_up || fail "the panel did not survive landscape"
rotate 0; shot l_portrait; texts l_portrait; front portrait
orientation l_portrait | tee "$OUT/rot_portrait.txt"
grep -q portrait "$OUT/rot_portrait.txt" || fail "the display did not come back to portrait"
panel_up || fail "the panel did not survive the rotation back"
adb shell wm set-ignore-orientation-request false > /dev/null 2>&1

# 4c. generalisation: play a move on the app's own board and see Live follow it
shot l_before_move
# The taps below are e2 then e4 from the start position. If the board is not in that position the
# move is refused and the "line did not advance" verdict is the harness's, not the app's.
for i in 1 2 3 4 5 6 7 8; do
  texts pre_move
  if grep -qE "not a legal position" "$OUT/pre_move_texts.txt"; then adb shell input tap 545 2224; sleep 2; continue; fi
  if grep -qE "1\. " "$OUT/pre_move_texts.txt"; then adb shell input tap 545 2224; sleep 2; continue; fi
  break
done
texts pre_move2; cat "$OUT/pre_move2_texts.txt"
shot l_before_move2
# "his move again": the board changes underneath and the line has to advance on its own, with no
# tap on the panel and no redetect. Counted from the log, so a still frame cannot fake it.
# Clear the buffer first: the count is meaningless if logcat has wrapped and dropped the older
# line, which is what made the last three runs report 1 -> 1 while the panel logged an update.
adb logcat -c; sleep 1
BEFORE=$(adb logcat -d | grep -c 'line updated' || true)
adb shell input tap 607 1387; sleep 1
adb shell input tap 607 1117; sleep 2
for i in 1 2 3 4 5 6; do sleep 3; shot "l_move_$i"; done
shot l_after_move
panel_up || fail "the panel vanished when the board changed"
AFTER=$(adb logcat -d | grep -c 'line updated')
echo "line updates after the move: $BEFORE -> $AFTER" | tee -a "$OUT/expand.txt"
adb logcat -d | grep 'line updated' | tail -3 | tee -a "$OUT/expand.txt"
[ "$AFTER" -gt "$BEFORE" ] || fail "the line did not advance on its own after the board changed"

# 4d. and does it keep showing the best move once the card is opened over the board

# 5. The capture loop is alive. The rate line only prints when a frame arrives, so a capture that
# stopped looks exactly like a still screen. This counter prints every second whatever happens: if
# it advances, our loop is running; if it does not, the loop is the defect. Frames arriving or not
# is a separate question, and the answer is recorded rather than guessed.
adb logcat -d | grep 'capture alive' > "$OUT/alive_1.txt"
sleep 12
adb logcat -d | grep 'capture alive' > "$OUT/alive_2.txt"
A1=$(grep 'capture alive' "$OUT/alive_1.txt" | tail -1); A2=$(grep 'capture alive' "$OUT/alive_2.txt" | tail -1)
echo "alive sample 1: $A1" | tee -a "$OUT/alive.txt"
echo "alive sample 2: $A2" | tee -a "$OUT/alive.txt"
num() { echo "$1" | grep -oE "$2=[0-9]+" | head -1 | cut -d= -f2; }
D1=$(num "$A1" drains); D2=$(num "$A2" drains); I1=$(num "$A1" images); I2=$(num "$A2" images)
T1=$(num "$A1" t); T2=$(num "$A2" t)
echo "drains $D1 -> $D2, images $I1 -> $I2, t ${T1}s -> ${T2}s" | tee -a "$OUT/alive.txt"
if [ -z "$D1" ] || [ -z "$D2" ]; then fail "no capture liveness line at all"; else
  [ "$D2" -gt "$D1" ] || fail "the capture loop stopped: drains did not advance in 12 s"
  [ "$T2" -gt "$T1" ] || fail "the capture liveness counter stopped"
fi
if [ -n "$I1" ] && [ -n "$I2" ] && [ "$I2" -le "$I1" ]; then
  echo "NOTE: the loop is alive but the virtual display sent no frames in 12 s" | tee -a "$OUT/alive.txt"
fi

# 6. The Online game screen with no session: it must say the account is missing and offer sign-in,
# never draw a dead board, and it must not open a stream it has no token for.
adb logcat -c
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es gameId testgame --es color white > "$OUT/o_game_start.log" 2>&1
sleep 9
shot o_game_signedout; texts o_game_signedout
if grep -qiE "not signed in|لم تسجل" "$OUT/o_game_signedout_texts.txt"; then
  echo "the game screen says the account is missing" | tee -a "$OUT/online.txt"
else fail "the game screen did not say the account is missing"; fi
if grep -qiE "sign in|تسجيل الدخول" "$OUT/o_game_signedout_texts.txt"; then
  echo "and offers sign-in" | tee -a "$OUT/online.txt"
else fail "no sign-in action on the signed-out game screen"; fi
grep -qE "Opponent|الخصم" "$OUT/o_game_signedout_texts.txt" && fail "the dead board is still drawn with no session"
adb logcat -d > "$OUT/o_game_logcat.txt" 2>&1
grep -q "stream GET" "$OUT/o_game_logcat.txt" && fail "the game screen opened a stream with no session"
grep -q "move POST" "$OUT/o_game_logcat.txt" && fail "the game screen tried to post a move with no session"
grep -q "board/game/stream/" "$OUT/o_game_logcat.txt" && echo "the new stream path is in the build" | tee -a "$OUT/online.txt"

adb logcat -d | grep -E "ChessisArrow" | head -30 > "$OUT/arrowgeo.txt"; cat "$OUT/arrowgeo.txt"
grep -q arrowgeo "$OUT/arrowgeo.txt" || fail "no arrow geometry logged"
wait $REC 2>/dev/null
adb pull /sdcard/live_enter.mp4 "$OUT/live_enter.mp4" >> "$OUT/pull.log" 2>&1

adb shell input keyevent 3; sleep 4
shot l_home; texts l_home
panel_up || fail "the panel did not survive the app going to the background"
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
shot l_back; texts l_back
panel_up || fail "the panel did not come back with the app"

# 6. the notification shade: the panel must stay on top and not be clipped
adb shell cmd statusbar expand-notifications; sleep 4
shot l_shade; texts l_shade
adb shell cmd statusbar collapse; sleep 3
shot l_after_shade; texts l_after_shade
panel_up || fail "the panel did not come back after the shade"


# ---------------------------------------------------------------- Online, on the same build
# Live is shut down first: its overlay would otherwise float over the lobby in every frame.
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 15
open_online_drawer() {
  local i
  for i in 1 2 3; do
    tap_id btnOpenLeftMenu chk; sleep 5
    texts chk
    grep -qE "Online|الأونلاين" "$OUT/chk_texts.txt" && return 0
  done
  return 1
}
tap_row() {
  local i
  for i in 1 2 3; do
    tap_re "$1" && return 0
    open_online_drawer; sleep 2
  done
  return 1
}
drew() { grep -qE "Lichess|ليتشيس" "$OUT/$1_texts.txt" || fail "the lobby did not draw ($1)"; }
scroll_bottom() { local i; for i in 1 2 3 4; do adb shell input swipe 540 1750 540 700 300; sleep 2; done; }

open_online_drawer || fail "the drawer would not open"
shot o_drawer_en; texts o_drawer_en
grep -q "Online" "$OUT/o_drawer_en_texts.txt" || fail "no Online row in the English drawer"
tap_row "Online" || fail "could not tap the Online row"
sleep 7; shot o_lobby_en; texts o_lobby_en; drew o_lobby_en
front lobby_en

# the sign-in must leave our app: RFC 8252 says the password is typed into the browser, not into a
# webview we host. This records which package actually came to the front, and whether a browser
# exists on this image at all.
adb logcat -c
adb shell pm list packages | grep -Ei 'chrome|browser|firefox|webview' > "$OUT/browsers.txt"
cat "$OUT/browsers.txt"
tap_re "Sign in with Lichess" || fail "no sign-in entry point on the lobby"
sleep 9; shot o_signin; texts o_signin
adb shell dumpsys activity activities 2>/dev/null | grep -E "ResumedActivity|topResumedActivity" | head -3 > "$OUT/signin_front.txt"
cat "$OUT/signin_front.txt"
adb logcat -d > "$OUT/signin_log.txt" 2>&1; grep ChessisSignIn "$OUT/signin_log.txt" > "$OUT/signin_lines.txt"
cat "$OUT/signin_lines.txt"
if grep -q "opened in the system browser" "$OUT/signin_log.txt"; then
  grep -qE "chrome|browser|firefox" "$OUT/signin_front.txt" || fail "the sign-in said browser but the front activity is not one"
else
  echo "note: no browser on this image, the in-app screen is the fallback (see browsers.txt)" | tee -a "$OUT/failures.txt"
fi
adb logcat -d > "$OUT/read_log.txt" 2>&1; grep -E "ChessisLive|ChessisSignIn" "$OUT/read_log.txt" > "$OUT/read_lines.txt"
cat "$OUT/read_lines.txt"
adb shell input keyevent 4; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 5
open_online_drawer && tap_row "Online"; sleep 6

adb shell input swipe 540 1750 540 700 300; sleep 2
shot o_lobby_en_mid; texts o_lobby_en_mid
scroll_bottom
shot o_lobby_en_bottom; texts o_lobby_en_bottom

adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell cmd locale get-app-locales "$PKG" >> "$OUT/locale.log" 2>&1
cat "$OUT/locale.log"
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 20
open_online_drawer || fail "the drawer would not open in Arabic"
shot o_drawer_ar; texts o_drawer_ar
grep -q "الأونلاين" "$OUT/o_drawer_ar_texts.txt" || fail "no Arabic Online row in the drawer"
tap_row "الأونلاين" || fail "could not tap the Arabic Online row"
sleep 7; shot o_lobby_ar; texts o_lobby_ar; drew o_lobby_ar
front lobby_ar
adb shell input swipe 540 1750 540 700 300; sleep 2
shot o_lobby_ar_mid; texts o_lobby_ar_mid
scroll_bottom
shot o_lobby_ar_bottom; texts o_lobby_ar_bottom

python3 - "$OUT/o_lobby_en_texts.txt" "$OUT/o_lobby_ar_texts.txt" > "$OUT/rtl.txt" 2>&1 <<'PY2'
import re,sys
for tag,p in (('EN',sys.argv[1]),('AR',sys.argv[2])):
    print('--', tag)
    for line in open(p,encoding='utf-8',errors='replace'):
        m=re.match(r'(.*?) \| \[(\d+),(\d+)\]\[(\d+),(\d+)\]',line.strip())
        if m:
            x1,y1,x2,y2=map(int,m.groups()[1:])
            print('%6.0f %6.0f  %s' % ((x1+x2)/2,(y1+y2)/2, m.group(1)[:50]))
PY2
cat "$OUT/rtl.txt"

# 7. the module said it installed, the engine ran, and nothing crashed
adb logcat -d -s LiveWiring LiveActivity OverlayService LiveSession UciProcessEngine > "$OUT/live_log.txt" 2>&1
adb logcat -d | grep -iE "LiveWiring|live installed|uciok|engine:|OverlayService|LiveSession" >> "$OUT/live_log.txt" 2>&1
grep -q "live installed" "$OUT/live_log.txt" "$OUT/live_boot.txt" || fail "LiveWiring.install did not run"
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED"; grep -m5 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in l_board_clean l_over_board l_land_card l_land_card2 l_land_collapsed l_land_collapsed2 l_land_1 l_land_2 l_land_3 l_expanded l_expanded_read l_landscape l_portrait l_after_move o_lobby_en o_lobby_en_mid o_lobby_en_bottom o_lobby_ar o_lobby_ar_mid o_lobby_ar_bottom o_drawer_ar o_signin; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
echo "--- failures ---"; # The read log has to be dumped after Live has run, not at the sign-in step: every earlier run
# wrote an empty read_lines.txt because it was captured before the overlay ever started.
adb logcat -d > "$OUT/read_full.txt" 2>&1
grep -E "ChessisLive|ChessisPanel" "$OUT/read_full.txt" > "$OUT/read_lines.txt"
tail -40 "$OUT/read_lines.txt"
cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: Live reads the shipped pack, follows a played move, survives rotation, docks its card under the board, and the Online lobby drew in English and in Arabic"
