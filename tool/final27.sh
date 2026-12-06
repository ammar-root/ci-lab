#!/bin/bash
# final27: final26 proved the drawer rows are injected (logcat, both languages) but never opened the
# drawer itself: open_drawer() swiped from x=3, which API 34 reads as the back gesture, so the app
# answered with its exit prompt and both drawer frames were the dialog. Tap the app's own menu
# button ("Open menu" / btnOpenLeftMenu) instead, and close the drawer by tapping the scrim.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }

dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    t = m.group(1).strip()
    if t:
        print('%s | [%s,%s][%s,%s]' % (t, m.group(2), m.group(3), m.group(4), m.group(5)))
PY
}
tap_text() {
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
try:
    x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
except Exception:
    sys.exit(0)
for m in re.finditer(r'text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    if re.search(sys.argv[2], m.group(1), re.IGNORECASE):
        a, b, c, d = map(int, m.groups()[1:])
        print((a + c) // 2, (b + d) // 2)
        break
PY
)
  [ -n "$coords" ] || { echo "no view for /$2/"; return 1; }
  echo "tap $coords for /$2/"; adb shell input tap $coords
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
clear_sheets() {
  for i in 1 2 3 4 5 6; do
    dump_ui "$OUT/_sheet.xml"
    texts "$OUT/_sheet.xml"
    if tap_text "$OUT/_sheet.xml" '^(CONTINUE|متابعة)$'; then sleep 4; continue; fi
    if tap_text "$OUT/_sheet.xml" '^(Intermediate|متوسط)$'; then sleep 4; continue; fi
    echo "no first-run sheet up"; return 0
  done
  return 0
}
# never start a swipe at x=3: on API 34 that is the system back gesture, and the app answers with
# "Do you want to Exit the App?" instead of opening the drawer.
open_drawer() {
  dump_ui "$OUT/_menu.xml"
  if tap_desc "$OUT/_menu.xml" '^(Open menu|افتح القائمة|فتح القائمة)$'; then sleep 3; return 0; fi
  if tap_text "$OUT/_menu.xml" '^(Open menu)$'; then sleep 3; return 0; fi
  echo "no menu button on screen; swiping from inside the content area"
  adb shell input swipe 150 1750 900 1750 250; sleep 3
}
kill_dialog() {
  dump_ui "$OUT/_dlg.xml"
  if grep -q "isn't responding" "$OUT/_dlg.xml"; then
    tap_text "$OUT/_dlg.xml" '^Wait$' || tap_text "$OUT/_dlg.xml" '^Close app$'
    sleep 3
  fi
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
adb shell "mkdir -p /data/data/$PKG/shared_prefs"
adb shell "cat > /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml" <<'X'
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
</map>
X
UID_APP=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r')
adb shell chown $UID_APP:$UID_APP /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
adb shell chmod 660 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml

# ---------- English ----------
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
clear_sheets; kill_dialog
dump_ui "$OUT/12_challenge.xml"; texts "$OUT/12_challenge.xml"; adb exec-out screencap -p > "$OUT/12_challenge.png"
tap_text "$OUT/12_challenge.xml" '^ACCEPT CHALLENGE$|^اقبل التحدي$' && { sleep 14; kill_dialog; dump_ui "$OUT/10_offline.xml"; texts "$OUT/10_offline.xml"; adb exec-out screencap -p > "$OUT/10_offline.png"; }
# the drawer over the live game screen: this is the frame main is waiting for
kill_dialog
open_drawer
kill_dialog; dump_ui "$OUT/02_drawer_en.xml"; texts "$OUT/02_drawer_en.xml"
adb exec-out screencap -p > "$OUT/02_drawer_en.png"
grep -qE "^(Online|Live Chess|Live) \|" "$OUT/02_drawer_en.xml.txt" || fail "our rows are not in the English drawer"
grep -q "ammar.chess" "$OUT/02_drawer_en.xml.txt" || fail "our header is not in the English drawer"
grep -qE "^(About|Feedback) \|" "$OUT/02_drawer_en.xml.txt" && fail "a stock row we remove is still in the English drawer"
# from the drawer into the bot picker, so the picker frame comes with the same run
tap_text "$OUT/02_drawer_en.xml" '^Play chess$|^Play Chess$' && { sleep 6; kill_dialog; dump_ui "$OUT/11_picker.xml"; texts "$OUT/11_picker.xml"; adb exec-out screencap -p > "$OUT/11_picker.png"; }
adb shell input tap 980 1200; sleep 2
kill_dialog; dump_ui "$OUT/01_main_en.xml"; texts "$OUT/01_main_en.xml"; adb exec-out screencap -p > "$OUT/01_main_en.png"
adb logcat -d | grep -E "ChessisDrawer|ChessisPlayers" | tail -60 > "$OUT/log_en.txt"

# ---------- Arabic ----------
adb shell "cmd locale set-app-locales $PKG --locales ar-EG" > "$OUT/locale.log" 2>&1
adb shell "cmd locale get-app-locales $PKG" >> "$OUT/locale.log" 2>&1
adb shell am force-stop "$PKG"; sleep 3
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 18
clear_sheets; kill_dialog; adb exec-out screencap -p > "$OUT/06_main_ar.png"
kill_dialog
open_drawer
kill_dialog; dump_ui "$OUT/07_drawer_ar.xml"; texts "$OUT/07_drawer_ar.xml"
adb exec-out screencap -p > "$OUT/07_drawer_ar.png"
grep -q "الأونلاين" "$OUT/07_drawer_ar.xml.txt" || fail "our Arabic Online row is missing after the language switch"
grep -qE "^حول \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic About row is still there"
grep -qE "^(الملاحظات) \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic Feedback row is still there"
adb shell input tap 980 1200; sleep 2
adb exec-out screencap -p > "$OUT/08_main_ar_closed.png"
adb logcat -d | grep -E "ChessisDrawer|AndroidRuntime|FATAL" | tail -60 > "$OUT/log_ar.txt"
if grep -q 'FATAL EXCEPTION' "$OUT/log_ar.txt"; then fail "the app crashed during the language switch"; fi

for f in 01_main_en 02_drawer_en 06_main_ar 07_drawer_ar 10_offline 11_picker; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: drawer ours in English and in Arabic after the language switch"
