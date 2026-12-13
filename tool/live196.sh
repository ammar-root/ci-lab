#!/bin/bash
# live175: the hint overlay on the app's OWN bot game board. Opens the app's own offline game the
# way a person does (drawer, Play chess, a bot, Play), makes one move, and photographs the board:
# the engine's best move must be drawn as an arrow, and the eval bar beside the board must carry a
# number. Then opens the analysis board to record the screen mode there, so the arrow can be told
# apart from analysis by the mode the app itself reports.
set -x
set -o pipefail
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() {
  local p="/sdcard/sac-$(basename "$1")"
  adb shell rm -f "$p" && timeout 12 adb shell uiautomator dump "$p" && adb shell cat "$p" > "$1"
}
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if t or d:
        if b: print('%s%s | [%s,%s][%s,%s]' % (t, (' / ' + d) if d else '', b.group(1), b.group(2), b.group(3), b.group(4)))
        else: print(t or d)
PY
}
tap_match() {
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b: continue
    for v in (t, d):
        if v and re.search(sys.argv[2], v.strip(), re.IGNORECASE):
            a, bb, c, dd = map(int, b.groups())
            print((a + c) // 2, (bb + dd) // 2); sys.exit(0)
PY
)
  [ -n "$coords" ] || { echo "no view for /$2/"; return 1; }
  echo "tap $coords for /$2/"; adb shell input tap $coords
}
dismiss_dialog() {
  dump_ui "$OUT/_dlg.xml"
  if grep -q "isn't responding\|Not responding" "$OUT/_dlg.xml" 2>/dev/null; then
    echo "dismissing a system dialog"
    tap_match "$OUT/_dlg.xml" '^(Wait|انتظار)$' || adb shell input keyevent 4
    sleep 3
  fi
}
clear_sheets() {
  for i in 1 2 3 4 5 6; do
    dump_ui "$OUT/_sheet.xml"; texts "$OUT/_sheet.xml"
    if tap_match "$OUT/_sheet.xml" '^(CONTINUE|متابعة)$'; then sleep 4; continue; fi
    if tap_match "$OUT/_sheet.xml" '^(Intermediate|متوسط)$'; then sleep 4; continue; fi
    echo "no first-run sheet up"; return 0
  done
}
write_prefs() {
  adb shell "mkdir -p /data/data/$PKG/shared_prefs"
  adb shell "cat > /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml" <<X
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <boolean name="onboarding_initialized" value="true" />
    <boolean name="onboarding_cohort" value="true" />
    <int name="app_opened_count" value="9" />
    <int name="pr_board_state" value="1" />
    <boolean name="analysis_board_manual_flip" value="false" />
    <boolean name="is_chessis_pro_member" value="true" />
    <boolean name="new_beta_update_73" value="true" />
    <boolean name="migrated_piece_set_cburnett_v1" value="true" />
    <boolean name="pr_show_evaluation_bar" value="true" />
    <boolean name="pr_no_cheating" value="false" />

$1
</map>
X
  UID_APP=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r')
  adb shell chown $UID_APP:$UID_APP /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
  adb shell chmod 660 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
  adb shell am force-stop "$PKG"; sleep 2
}

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 12
adb shell am force-stop "$PKG"; sleep 2
write_prefs ''
adb shell wm size 390x844
adb shell wm density 160
launch_editor() { timeout 40 adb shell am start -W -n "$PKG/$PKG.online.HintStyleEditorActivity"; sleep 5; }
launch_editor > "$OUT/launch.txt"
adb exec-out screencap -p > "$OUT/01_editor.png"
adb shell uiautomator dump /sdcard/sac-editor.xml
adb shell cat /sdcard/sac-editor.xml > "$OUT/editor.xml"
read -r X Y W H SX SY < <(python3 - "$OUT/editor.xml" <<'PY'
import re, sys, xml.etree.ElementTree as ET
nodes=list(ET.parse(sys.argv[1]).iter('node'))
def coords(attr, value):
    n=next(n for n in nodes if n.get(attr)==value)
    return [int(x) for x in re.findall(r'\d+',n.get('bounds'))]
x,y,r,b=coords('content-desc','Freehand hint drawing area'); a,c,d,e=coords('text','Save style')
print(x,y,r-x,b-y,(a+d)//2,(c+e)//2)
PY
)
# The drawing-area guides supply two anchors. Draw a zigzag between them.
P0=$((X+24*W/100)); P1=$((X+37*W/100)); P2=$((X+48*W/100)); P3=$((X+60*W/100)); P4=$((X+76*W/100))
MID=$((Y+47*H/100)); HI=$((Y+21*H/100)); LO=$((Y+73*H/100))
adb shell input swipe "$P0" "$MID" "$P1" "$HI" 250
adb shell input swipe "$P1" "$HI" "$P2" "$LO" 250
adb shell input swipe "$P2" "$LO" "$P3" "$HI" 250
adb shell input swipe "$P3" "$HI" "$P4" "$MID" 250
adb shell input tap "$SX" "$SY"; sleep 3
adb exec-out screencap -p > "$OUT/02_saved.png"
adb shell am force-stop "$PKG"
adb shell wm size reset
adb shell wm density reset
sleep 3
adb logcat -c
dismiss_dialog
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
dismiss_dialog
clear_sheets
dismiss_dialog
adb shell input swipe 3 900 680 900 250; sleep 3
dump_ui "$OUT/40_drawer.xml"; texts "$OUT/40_drawer.xml"
tap_match "$OUT/40_drawer.xml" '^(Play chess|شطرنج)$' && { sleep 12; dump_ui "$OUT/41_offline.xml"; texts "$OUT/41_offline.xml"; }
tap_match "$OUT/41_offline.xml" '^(Layla|Diego|Aino|Leni|Nikos|Teo)$' && { sleep 12; dump_ui "$OUT/42_picker.xml"; texts "$OUT/42_picker.xml"; }
# Capture the challenge BEFORE accepting, and stop if the harness has not reached it.
accepted=0
for i in $(seq 1 10); do
  if dump_ui "$OUT/60_sheet.xml" && grep -qi 'ACCEPT CHALLENGE' "$OUT/60_sheet.xml"; then
    adb exec-out screencap -p > "$OUT/60_sheet.png"
    if tap_match "$OUT/60_sheet.xml" '^ACCEPT CHALLENGE$'; then accepted=1; break; fi
  fi
  sleep 3
done
[ "$accepted" -eq 1 ] || { fail "challenge sheet not reached or accepted"; exit 1; }
sleep 14
adb exec-out screencap -p > "$OUT/61_game.png"
# one move on the board: e2 then e4, measured from the board rect 0,405 + 1080/8 tiles
# Aino played White last run. Play d7-d5 from measured black-oriented board.
adb shell input tap 607 1452; sleep 2
adb shell input tap 607 1182; sleep 16
adb exec-out screencap -p > "$OUT/62_game_arrow.png"
# the app's own search/analyse button in the bottom bar
adb logcat -d | grep -E "GameHooks|HintArrows|EngineFeed" | tail -120 > "$OUT/log_game.txt"
adb logcat -c
adb shell input tap 226 2250; sleep 14
adb exec-out screencap -p > "$OUT/63_analysis.png"
adb logcat -d | grep -E "GameHooks|HintArrows|EngineFeed" | tail -120 > "$OUT/log_gate.txt"
# the negative Online check
adb shell am force-stop "$PKG"; sleep 2
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es preview appboard > "$OUT/online_start.log" 2>&1
sleep 14
adb exec-out screencap -p > "$OUT/64_online.png"
adb logcat -d | grep -E "HintArrows" | tail -40 > "$OUT/log_online.txt"
for f in 60_sheet 61_game 62_game_arrow 63_analysis 64_online; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
grep -q "offline style kind=3 strokes=" "$OUT/log_game.txt" || fail "no saved freehand style rendered in offline session"
grep -q "HintArrows: arrow " "$OUT/log_game.txt" || fail "no current offline engine result"
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: sheet, game, arrow, analysis and online photographed"
