#!/bin/bash
# final30: photograph the rebuilt online game screen. The screen is opened with its preview extra,
# which draws a fixed six-move game with no server and no account, so the layout can be judged
# before a real Lichess game exists. Then change the app's piece set and board colour in the app's
# own preferences and open it again: the board must follow the app's Settings.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
sha256sum "$APK" > "$OUT/apk_sha256.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
pat = re.compile(r'<node[^>]*>')
def attr(tag, name):
    m = re.search(name + r'="([^"]*)"', tag)
    return m.group(1) if m else ''
for m in pat.finditer(x):
    tag = m.group(0)
    t = (attr(tag, 'text') or attr(tag, 'content-desc')).strip()
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if t and b:
        print('%s | [%s,%s][%s,%s]' % ((t,) + b.groups()))

    t = m.group(1).strip()
    if t:
        print('%s | [%s,%s][%s,%s]' % (t, m.group(2), m.group(3), m.group(4), m.group(5)))
PY
}
tap_desc() {
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
try:
    x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
except Exception:
    sys.exit(0)
for m in re.finditer(r'content-desc="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    if re.search(sys.argv[2], m.group(1), re.IGNORECASE):
        a, b, c, d = map(int, m.groups()[1:])
        print((a + c) // 2, (b + d) // 2)
        break
PY
)
  [ -n "$coords" ] || { echo "no view for desc /$2/"; return 1; }
  echo "tap $coords for desc /$2/"; adb shell input tap $coords
}
open_game() { adb shell am start -n "$PKG/$GAME" --es preview 1 --es color "$1" >/dev/null 2>&1; sleep 8; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

# launch once so the app creates its files, then write the prefs that skip the first-run sheets
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 12
adb shell am force-stop "$PKG"; sleep 2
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
$1
</map>
X
  UID_APP=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r')
  adb shell chown $UID_APP:$UID_APP /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
  adb shell chmod 660 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
  adb shell am force-stop "$PKG"; sleep 2
}

# ---------- the app's own default look ----------
write_prefs ''
adb logcat -c
open_game white
dump_ui "$OUT/20_game_white.xml"; texts "$OUT/20_game_white.xml"
adb exec-out screencap -p > "$OUT/20_game_white.png"
grep -q "menu" "$OUT/20_game_white.xml.txt" || fail "the game screen has no bottom bar"
tap_desc "$OUT/20_game_white.xml" '^flip board$' && { sleep 3; dump_ui "$OUT/21_game_flip.xml"; adb exec-out screencap -p > "$OUT/21_game_flip.png"; }
tap_desc "$OUT/21_game_flip.xml" '^more options$' && { sleep 3; dump_ui "$OUT/22_game_more.xml"; texts "$OUT/22_game_more.xml"; adb exec-out screencap -p > "$OUT/22_game_more.png"; }
tap_desc "$OUT/22_game_more.xml" '^previous move$' && { sleep 2; tap_desc "$OUT/22_game_more.xml" '^previous move$'; sleep 2; dump_ui "$OUT/23_game_back.xml"; adb exec-out screencap -p > "$OUT/23_game_back.png"; }
adb logcat -d | grep -E "ChessisOnlineGame|ChessisOnlineBoard|ChessisHostBoard" | tail -30 > "$OUT/log_game.txt"

# ---------- the same screen after changing the app's own settings ----------
write_prefs '    <string name="piece_set">cburnett</string>
    <int name="theme_custom_board_color" value="-15098798" />'
adb logcat -c
open_game white
dump_ui "$OUT/24_game_set2.xml"; adb exec-out screencap -p > "$OUT/24_game_set2.png"
adb logcat -d | grep -E "ChessisOnlineBoard|ChessisHostBoard" | tail -20 > "$OUT/log_set2.txt"
grep -q "set=cburnett" "$OUT/log_set2.txt" || fail "the board did not pick up the app's piece set"
grep -q "board colour from the app's theme" "$OUT/log_set2.txt" || fail "the board did not pick up the app's board colour"


# ---------- a cold colour, to judge the two tones ----------
write_prefs '    <string name="piece_set">cburnett</string>
    <int name="theme_custom_board_color" value="-13674836" />'
open_game white
adb exec-out screencap -p > "$OUT/26_game_blue.png"

# ---------- black at the bottom ----------
open_game black
adb exec-out screencap -p > "$OUT/25_game_black.png"

for f in 20_game_white 21_game_flip 22_game_more 23_game_back 24_game_set2 25_game_black 26_game_blue; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: the online game screen draws, flips, steps back, and follows the app's piece set and board colour"

# ---------- the app's own offline (bot) game screen: the bar we must copy literally ----------
# Nothing here judges our screens. It records the app's own bar: its buttons and their resource ids,
# the three-dot menu's exact options, and what search does, so the online bar can be built from the
# app's own resources instead of redrawn approximations.
tap_desc_or_text() {
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b:
        continue
    for v in (t, d):
        if v and re.search(sys.argv[2], v.strip(), re.IGNORECASE):
            a, bb, c, dd = map(int, b.groups())
            print((a + c) // 2, (bb + dd) // 2)
            sys.exit(0)
PY
)
  [ -n "$coords" ] || { echo "no view for /$2/"; return 1; }
  echo "tap $coords for /$2/"; adb shell input tap $coords
}
clear_sheets() {
  for i in 1 2 3 4 5 6; do
    dump_ui "$OUT/_sheet.xml"; texts "$OUT/_sheet.xml"
    if tap_desc_or_text "$OUT/_sheet.xml" '^(CONTINUE|متابعة)$'; then sleep 4; continue; fi
    if tap_desc_or_text "$OUT/_sheet.xml" '^(Intermediate|متوسط)$'; then sleep 4; continue; fi
    echo "no first-run sheet up"; return 0
  done
}

adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
clear_sheets
adb shell input swipe 3 900 680 900 250; sleep 3
dump_ui "$OUT/40_drawer.xml"; texts "$OUT/40_drawer.xml"
tap_desc_or_text "$OUT/40_drawer.xml" '^(Play chess|شطرنج)$' && { sleep 12; dump_ui "$OUT/41_offline.xml"; texts "$OUT/41_offline.xml"; adb exec-out screencap -p > "$OUT/41_offline.png"; }
tap_desc_or_text "$OUT/41_offline.xml" '^(Layla|Diego|Aino|Leni|Nikos|Teo)$' && { sleep 6; dump_ui "$OUT/42_picker.xml"; texts "$OUT/42_picker.xml"; adb exec-out screencap -p > "$OUT/42_picker.png"; }
for label in '^(Play|Play game|ابدأ|متابعة|Continue|Start)$' '^(Play as white|Play as black)$'; do
  tap_desc_or_text "$OUT/42_picker.xml" "$label" && { sleep 8; break; }
done
dump_ui "$OUT/43_botgame.xml"; texts "$OUT/43_botgame.xml"
adb exec-out screencap -p > "$OUT/43_botgame.png"
grep -qiE "resign|more options|search" "$OUT/43_botgame.xml.txt" || fail "the bot game screen did not open"

# the three-dot menu, whatever it actually is
tap_desc_or_text "$OUT/43_botgame.xml" '^(more options|more|المزيد)$' && { sleep 4; dump_ui "$OUT/44_menu.xml"; texts "$OUT/44_menu.xml"; adb exec-out screencap -p > "$OUT/44_menu.png"; }
# close it again and see what search opens
adb shell input keyevent 4; sleep 2
tap_desc_or_text "$OUT/43_botgame.xml" '^(search|analyze|بحث|تحليل)$' && { sleep 6; dump_ui "$OUT/45_search.xml"; texts "$OUT/45_search.xml"; adb exec-out screencap -p > "$OUT/45_search.png"; }
adb shell input keyevent 4; sleep 2
# the ends of the move list: previous at move 0, next at the last move
for n in 1 2 3 4 5 6; do
  tap_desc_or_text "$OUT/43_botgame.xml" '^(previous move|الحركة السابقة)$' && sleep 1
done
dump_ui "$OUT/46_prev_end.xml"; texts "$OUT/46_prev_end.xml"; adb exec-out screencap -p > "$OUT/46_prev_end.png"
adb logcat -d | grep -iE "Chessis|menu|hint" | tail -60 > "$OUT/log_offline.txt"
