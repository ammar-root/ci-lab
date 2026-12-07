#!/bin/bash
# final94: create a Lichess test account in the emulator's browser, sign in through the app's own
# authorize URL, and watch whether the return leg lands and the lobby flips.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
shot_now() { adb exec-out screencap -p > "$1"; }
pair() { shot_now "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
top() { adb shell dumpsys activity activities | grep -E "topResumedActivity" | head -2; }
clearsheets() { local n=0 f="$1"; while [ $n -lt 6 ]; do if grep -qE "Pick your board style|What's your level|first game|Welcome" "$f.xml"; then tapf "$f.xml" "^Close$" || tapf "$f.xml" "(?i)close"; n=$((n+1)); sleep 3; pair "$f"; else break; fi; done; echo "sheets closed: $n"; }
fill_field() { local f="$1" pat="$2" val="$3" c; c=$(python3 "$D/ui_field.py" "$f" "$pat"); [ -n "$c" ] || { echo "no field for /$pat/"; return 1; }; echo "field /$pat/ at $c"; adb shell input tap $c; sleep 1; adb shell input text "$val"; sleep 1; }
open_lobby() {
  local i
  for i in 1 2 3; do
    adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3
    pair "$OUT/40_try$i"
    if grep -q 'Play online on Lichess' "$OUT/40_try$i.xml"; then
      tapf "$OUT/40_try$i.xml" "Play online on Lichess" || adb shell input tap 367 1920
      sleep 4; pair "$OUT/41_lobby_try$i"; top | tee "$OUT/41_top$i.txt"
      if grep -q 'Sign in with Lichess' "$OUT/41_lobby_try$i.xml"; then echo "lobby open on try $i"; return 0; fi
    else
      clearsheets "$OUT/40_try$i"
    fi
  done
  return 1
}
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

# ---- 1. the test account, created in the emulator's own browser
USER="chessistest$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)"
set +x
PW="$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)"
set -x
echo "test account username: $USER"
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/signup" >/dev/null 2>&1
sleep 10; pair "$OUT/70_chrome"; top | tee "$OUT/70_top.txt"
if grep -q 'Welcome to Chrome' "$OUT/70_chrome.xml"; then tapf "$OUT/70_chrome.xml" "Use without an account"; sleep 8; pair "$OUT/71_chrome2"; fi
tapf "$OUT/71_chrome2.xml" "(?i)no thanks|not now|got it|continue" >/dev/null 2>&1 || echo "no sync dialog"
sleep 6; pair "$OUT/72_signup"; top | tee "$OUT/72_top.txt"
python3 "$D/ui_fields.py" "$OUT/72_signup.xml" | tee "$OUT/72_fields.txt"
fill_field "$OUT/72_signup.xml" "(?i)username" "$USER" | tee "$OUT/73_fill.txt"
pair "$OUT/73_filled"
fill_field "$OUT/73_filled.xml" "(?i)password" "$PW" | tee -a "$OUT/73_fill.txt"
pair "$OUT/74_filled"
python3 "$D/ui_fields.py" "$OUT/74_filled.xml" | tee "$OUT/74_fields.txt"
# the captcha: a plain arithmetic question on the page, if there is one
Q=$(grep -oE '[0-9]+ *[+*-] *[0-9]+' "$OUT/74_filled.xml.txt" | head -1)
if [ -n "$Q" ]; then
  ANS=$(python3 -c "print(eval('$Q'))")
  echo "captcha question found, answer length ${#ANS}"
  fill_field "$OUT/74_filled.xml" "(?i)answer|result|captcha|human|what" "$ANS" | tee -a "$OUT/73_fill.txt"
  pair "$OUT/75_captcha"
fi
tapf "$OUT/75_captcha.xml" "(?i)sign ?up|register|create account" || tapf "$OUT/74_filled.xml" "(?i)sign ?up|register|create account"
sleep 15; pair "$OUT/76_after_signup"; top | tee "$OUT/76_top.txt"

# ---- 2. the app's own sign-in, with the account now signed in on the browser
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
sleep 8; pair "$OUT/80_app"; clearsheets "$OUT/80_app"
open_lobby | tee "$OUT/80_lobby_status.txt"
L=$(ls -t "$OUT"/41_lobby_try*.xml 2>/dev/null | head -1)
adb logcat -c
echo "== tap the sign-in card on $L"; tapf "$L" "Sign in with Lichess" | tee "$OUT/81_tap.txt"
sleep 10; pair "$OUT/81_browser"; top | tee "$OUT/81_top.txt"
adb logcat -d | grep -oE "https://lichess\.org/[^ \"]{0,120}" | sort -u | head -5 | tee "$OUT/81_urls.txt"
tapf "$OUT/81_browser.xml" "(?i)accept|approve|authori[sz]e|allow|continue" >/dev/null 2>&1 || echo "no accept button on the page"
sleep 12; pair "$OUT/82_after_accept"; top | tee "$OUT/82_top.txt"
adb shell dumpsys activity activities | grep -E "ActivityRecord.*chessis" | head -10 | tee "$OUT/82_activities.txt"
adb logcat -d | grep -iE "chessis|oauth|token|START u0" | tail -60 | tee "$OUT/82_log.txt"

# ---- 3. did the lobby flip, and do the rows carry the real account
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
sleep 6; pair "$OUT/90_app_back"; clearsheets "$OUT/90_app_back"
open_lobby | tee -a "$OUT/80_lobby_status.txt"
L2=$(ls -t "$OUT"/41_lobby_try*.xml 2>/dev/null | head -1)
cp "$L2" "$OUT/91_lobby_after.xml"; cp "${L2%.xml}.png" "$OUT/91_lobby_after.png" 2>/dev/null
head -20 "$OUT/91_lobby_after.xml.txt"
echo "== prefs keys only (no values)"; adb shell ls /data/data/$PKG/shared_prefs 2>/dev/null | tee "$OUT/92_prefs.txt"
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml 2>/dev/null | grep -oE 'name="[^"]*"' | tee "$OUT/92_online_keys.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
