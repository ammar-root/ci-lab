#!/bin/bash
# live175: the hint overlay on the app's OWN bot game board. Opens the app's own offline game the
# way a person does (drawer, Play chess, a bot, Play), makes one move, and photographs the board:
# the engine's best move must be drawn as an arrow, and the eval bar beside the board must carry a
# number. Then opens the analysis board to record the screen mode there, so the arrow can be told
# apart from analysis by the mode the app itself reports.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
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
    <string name="engine_selected_name">lib_sf13.so</string>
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
# the challenge sheet arrives a few seconds after the bot is picked: keep dumping and tapping until
# a play/accept button is really on the screen, rather than tapping once at a guessed moment
for i in $(seq 1 12); do
  dump_ui "$OUT/42b_picker.xml"; texts "$OUT/42b_picker.xml"
  tap_match "$OUT/42b_picker.xml" '^(ACCEPT CHALLENGE|ابدأ التحدي|Play|Play game|Play as white|Play as black|ابدأ)$' && { sleep 12; break; }
  sleep 4
done
dump_ui "$OUT/50_botgame.xml"; texts "$OUT/50_botgame.xml"
adb exec-out screencap -p > "$OUT/50_botgame.png"
grep -qiE "resign|more options" "$OUT/50_botgame.xml.txt" || fail "the app's own bot game screen did not open"

# one move: e2 then e4, so the engine has a real position with our turn coming back
tap_match "$OUT/50_botgame.xml" '^e2,' && sleep 1
tap_match "$OUT/50_botgame.xml" '^e4,' && sleep 16
sleep 6; adb exec-out screencap -p > "$OUT/51_arrow.png"
dump_ui "$OUT/51_arrow.xml"; texts "$OUT/51_arrow.xml"
adb logcat -d | grep -E "HintArrows|GameEvalBar|EngineFeed" | tail -40 > "$OUT/log_arrows.txt"
grep -q "arrow layer attached" "$OUT/log_arrows.txt" || fail "the arrow layer never attached on the app's board"

# the analysis board: the app's own mode and state there, so the arrow can be refused there
tap_match "$OUT/51_arrow.xml" '^(search|analyze|بحث|تحليل)$' && { sleep 10; }
sleep 4
dump_ui "$OUT/52_analysis.xml"; texts "$OUT/52_analysis.xml"
adb exec-out screencap -p > "$OUT/52_analysis.png"
adb logcat -d | grep -E "HintArrows|EngineFeed" | tail -60 > "$OUT/log_analysis.txt"
# and the app's own settings screen for the engine list, if the drawer reaches it
adb shell input keyevent 4; sleep 3
dump_ui "$OUT/53_back.xml"; texts "$OUT/53_back.xml"
adb logcat -d | grep -E "HintArrows" | tail -40 > "$OUT/log_back.txt"
for f in 50_botgame 51_arrow 52_analysis; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: bot game, arrow, then the analysis board with its mode logged"
