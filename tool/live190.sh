#!/bin/bash
# live176: the sign-in gate, entered the way he enters it. Drawer -> the Online row -> the sign-in
# button. Three things are photographed: the system browser at the real lichess.org origin with its
# address bar visible; the app's own screen (never a password form); and the app again after the
# browser is dismissed. No password is typed anywhere and no account is used.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() {
  local p="/sdcard/sac-$(basename "$1")"
  rm -f "$1"
  for j in 1 2 3; do
    adb shell rm -f "$p" && timeout 10 adb shell uiautomator dump "$p" && adb shell cat "$p" > "$1" && grep -q '<hierarchy' "$1" && return 0
    sleep 2
  done
  return 1
}
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if (t or d) and b:
        print('%s%s | [%s,%s][%s,%s]' % (t, (' / ' + d) if d else '', b.group(1), b.group(2), b.group(3), b.group(4)))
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
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 -E "mCurrentFocus|mFocusedApp" | tr -d '\r'; }
clear_sheets() {
  for i in 1 2 3 4 5 6; do
    dump_ui "$OUT/_sheet.xml"; texts "$OUT/_sheet.xml"
    if grep -q "isn't responding" "$OUT/_sheet.xml" 2>/dev/null; then tap_match "$OUT/_sheet.xml" '^(Wait|انتظار)$' || adb shell input keyevent 4; sleep 3; continue; fi
    if tap_match "$OUT/_sheet.xml" '^(CONTINUE|متابعة)$'; then sleep 4; continue; fi
    if tap_match "$OUT/_sheet.xml" '^(Intermediate|متوسط)$'; then sleep 4; continue; fi
    echo "no sheet up"; return 0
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
adb shell settings put global hide_error_dialogs 0 >/dev/null 2>&1
adb shell pm list packages | grep -E "chrome|browser" > "$OUT/browsers.txt"

adb shell am force-stop "$PKG"; sleep 1
adb shell pm clear "$PKG" > "$OUT/pmclear.log" 2>&1
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 14
adb shell am force-stop "$PKG"; sleep 2
write_prefs ''
adb logcat -c
timeout 30 adb shell am start -W -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/amstart.log" 2>&1
for i in $(seq 1 9); do
  focus > "$OUT/focus_launch.txt"
  if dump_ui "$OUT/launch_dialog.xml"; then
    if grep -q "Pixel Launcher" "$OUT/launch_dialog.xml"; then
      tap_match "$OUT/launch_dialog.xml" '^Close app$' || true
    elif grep -q "Pick your board style" "$OUT/launch_dialog.xml"; then
      tap_match "$OUT/launch_dialog.xml" '^CONTINUE$' || true
    elif grep -Fq "$PKG/" "$OUT/focus_launch.txt"; then
      break
    fi
  fi
  sleep 2
done
focus > "$OUT/focus_launch.txt"
if ! grep -Fq "$PKG/" "$OUT/focus_launch.txt"; then
  fail "MainActivity did not have window focus after handling launch dialogs"
  adb exec-out screencap -p > "$OUT/59_start.png"
  adb shell dumpsys activity activities | grep -m5 -E "mResumedActivity|topResumedActivity" > "$OUT/activities.txt"
  exit 1
fi
clear_sheets
# a fresh launch can raise its own "exit the app?" prompt: answer no, then open the drawer
adb exec-out screencap -p > "$OUT/59_start.png"
dump_ui "$OUT/59_start.xml"; texts "$OUT/59_start.xml"
if grep -qi "Exit the App" "$OUT/59_start.xml.txt" 2>/dev/null; then tap_match "$OUT/59_start.xml" '^(NO|لا)$'; sleep 2; fi
for i in 1 2 3; do
  if dump_ui "$OUT/start_modal.xml" && grep -qi 'ACCEPT CHALLENGE' "$OUT/start_modal.xml"; then
    tap_match "$OUT/start_modal.xml" '^Close$' || { fail "challenge sheet has no Close action"; exit 1; }
    sleep 2
  else
    break
  fi
done
if dump_ui "$OUT/before_drawer.xml" && grep -qi 'ACCEPT CHALLENGE' "$OUT/before_drawer.xml"; then
  fail "challenge sheet did not close"; exit 1
fi
adb shell input swipe 3 900 680 900 250; sleep 3
adb exec-out screencap -p > "$OUT/60_drawer.png"
# The first swipe can also surface the app's exit prompt above the open drawer.
if dump_ui "$OUT/exit_over_drawer.xml" && grep -qi 'Exit the App' "$OUT/exit_over_drawer.xml"; then
  tap_match "$OUT/exit_over_drawer.xml" '^(NO|لا)$' || { fail "exit prompt has no No action"; exit 1; }
  sleep 2
fi
dump_ui "$OUT/60_drawer.xml"; texts "$OUT/60_drawer.xml"
tap_match "$OUT/60_drawer.xml" '^(Online|الأونلاين)$' || tap_match "$OUT/60_drawer.xml" 'Play online' || { fail "Online row was not reached"; exit 1; }
for i in $(seq 1 10); do
  focus > "$OUT/focus_online.txt"
  grep -q '\.online\.OnlineLobbyActivity' "$OUT/focus_online.txt" && break
  sleep 3
done
grep -q '\.online\.OnlineLobbyActivity' "$OUT/focus_online.txt" || { fail "drawer click did not open the Online lobby"; exit 1; }
dump_ui "$OUT/61_online.xml"; texts "$OUT/61_online.xml"
adb exec-out screencap -p > "$OUT/61_online.png"
focus > "$OUT/focus_online.txt"

# Do not capture or transfer OAuth URLs with query parameters. At a visible password page,
# verify the origin and take a screenshot without interacting with the page.
tapped=0
for i in $(seq 1 6); do
  if dump_ui "$OUT/62_signin_try.xml" && tap_match "$OUT/62_signin_try.xml" '^(Sign in|Sign in to Lichess|Sign in with Lichess|تسجيل الدخول إلى Lichess|تسجيل الدخول|سجّل الدخول)$'; then
    tapped=1; break
  fi
  sleep 3
done
[ "$tapped" -eq 1 ] || { fail "no native sign-in button reached"; exit 1; }
for i in $(seq 1 10); do
  focus > "$OUT/focus_browser.txt"
  grep -qiE "com\.android\.chrome|org\.chromium\.|com\.android\.browser" "$OUT/focus_browser.txt" && break
  sleep 3
done
if ! grep -qiE "com\.android\.chrome|org\.chromium\.|com\.android\.browser" "$OUT/focus_browser.txt"; then
  fail "no system browser window after the sign-in tap"
  adb exec-out screencap -p > "$OUT/63_after_tap.png"
  exit 1
fi
sleep 4
adb exec-out screencap -p > "$OUT/64_browser.png"
# dismissing the browser must land back in the app
adb shell input keyevent 4; sleep 4
focus > "$OUT/focus_back.txt"
adb exec-out screencap -p > "$OUT/65_back.png"
dump_ui "$OUT/65_back.xml"; texts "$OUT/65_back.xml"
grep -q "OnlineLobbyActivity" "$OUT/focus_back.txt" || fail "the app is not in front after dismissing the browser"

adb logcat -d | grep -F "sign-in opened in the system browser" | tail -5 > "$OUT/log_signin.txt"
for f in 61_online 64_browser 65_back; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "Captured browser and return; inspect screenshots to verify origin and exact return screen"
