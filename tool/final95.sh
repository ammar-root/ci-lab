#!/bin/bash
# final95: create the Lichess test account by field position, then run the app's sign-in from the
# lobby activity directly and watch the return leg.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
shot_now() { adb exec-out screencap -p > "$1"; }
pair() { shot_now "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
top() { adb shell dumpsys activity activities | grep -E "topResumedActivity" | head -2; }
fill_idx() { local f="$1" i="$2" val="$3" c; c=$(python3 "$D/ui_field_idx.py" "$f" "$i"); [ -n "$c" ] || { echo "no field #$i"; return 1; }; echo "field #$i at $c"; adb shell input tap $c; sleep 1; adb shell input text "$val"; sleep 1; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

# ---- 1. the test account, in the emulator's own browser
USER="chessistest$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)"
PW="$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)"
echo "test account username: $USER"
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/signup" >/dev/null 2>&1
sleep 10; pair "$OUT/70_chrome"
if grep -q 'Welcome to Chrome' "$OUT/70_chrome.xml"; then tapf "$OUT/70_chrome.xml" "Use without an account"; sleep 8; fi
tapf "$OUT/70_chrome.xml" "(?i)no thanks|not now|got it|continue" >/dev/null 2>&1 || echo "no sync dialog"
sleep 5; pair "$OUT/72_signup"
python3 "$D/ui_fields.py" "$OUT/72_signup.xml" | tee "$OUT/72_fields.txt"
fill_idx "$OUT/72_signup.xml" 0 "$USER" | tee "$OUT/73_fill.txt"
pair "$OUT/73_filled"
fill_idx "$OUT/73_filled.xml" 1 "$PW" | tee -a "$OUT/73_fill.txt"
pair "$OUT/74_filled"
python3 "$D/ui_fields.py" "$OUT/74_filled.xml" | tee "$OUT/74_fields.txt"
Q=$(grep -oE '[0-9]+ *[+*-] *[0-9]+' "$OUT/74_filled.xml.txt" | head -1)
if [ -n "$Q" ]; then ANS=$(python3 -c "print(eval('$Q'))"); echo "captcha: found a question, filling the answer"; fill_idx "$OUT/74_filled.xml" 2 "$ANS" | tee -a "$OUT/73_fill.txt"; pair "$OUT/75_captcha"; else echo "no arithmetic captcha on the page"; fi
B=$(ls -t "$OUT"/75_captcha.xml "$OUT"/74_filled.xml 2>/dev/null | head -1)
tapf "$B" "(?i)register|sign ?up|create" || tapf "$B" "register"
sleep 15; pair "$OUT/76_after_signup"; top | tee "$OUT/76_top.txt"
adb logcat -d | grep -iE "START u0.*lichess|Displayed.*chrome" | tail -5 | tee "$OUT/76_log.txt"

# ---- 2. the app's own sign-in, straight at the lobby activity
adb shell am start -n "$PKG/$LOBBY" >/dev/null 2>&1
sleep 6; pair "$OUT/80_lobby"; top | tee "$OUT/80_top.txt"
if ! grep -q 'Sign in with Lichess' "$OUT/80_lobby.xml"; then echo "no lobby card on the direct launch"; adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1; sleep 100; pair "$OUT/80b_board"; adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/80c_drawer"; tapf "$OUT/80c_drawer.xml" "Play online on Lichess" >/dev/null 2>&1 || echo "drawer route failed too"; sleep 4; pair "$OUT/80d_lobby"; top | tee "$OUT/80d_top.txt"; fi
L="$OUT/80_lobby.xml"; grep -q 'Sign in with Lichess' "$OUT/80d_lobby.xml" 2>/dev/null && L="$OUT/80d_lobby.xml"
adb logcat -c
echo "== tap the sign-in card on $L"; tapf "$L" "Sign in with Lichess" | tee "$OUT/81_tap.txt"
sleep 12; pair "$OUT/81_browser"; top | tee "$OUT/81_top.txt"
adb logcat -d | grep -oE "https://lichess\.org/[^ \"]{0,140}" | sort -u | head -5 | tee "$OUT/81_urls.txt"
tapf "$OUT/81_browser.xml" "(?i)accept|approve|authori[sz]e|allow" >/dev/null 2>&1 || echo "no accept control on the page"
sleep 14; pair "$OUT/82_after_accept"; top | tee "$OUT/82_top.txt"
adb shell dumpsys activity activities | grep -E "ActivityRecord.*chessis" | head -10 | tee "$OUT/82_activities.txt"
adb logcat -d | grep -iE "chessis|oauth|token|START u0" | tail -60 | tee "$OUT/82_log.txt"
adb shell am start -n "$PKG/$LOBBY" >/dev/null 2>&1
sleep 6; pair "$OUT/90_lobby_after"; top | tee "$OUT/90_top.txt"
head -20 "$OUT/90_lobby_after.xml.txt"
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml 2>/dev/null | grep -oE 'name="[^"]*"' | tee "$OUT/92_online_keys.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
