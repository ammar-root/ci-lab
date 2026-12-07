#!/bin/bash
# final93: probe - what the browser shows for the app's authorize URL, and what the Lichess signup form needs
set -x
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
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
sleep 140
pair "$OUT/50_coldstart"
clearsheets "$OUT/50_coldstart"
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3
pair "$OUT/60_drawer"
if ! grep -q 'Play online on Lichess' "$OUT/60_drawer.xml"; then clearsheets "$OUT/60_drawer"; adb shell input tap 90 2196 >/dev/null 2>&1; sleep 3; pair "$OUT/60_drawer"; fi
adb shell input tap 367 1920 >/dev/null 2>&1; sleep 4
pair "$OUT/61_lobby"
clearsheets "$OUT/61_lobby"
adb logcat -c
echo "== tap the sign-in card"; tapf "$OUT/61_lobby.xml" "Sign in with Lichess" | tee "$OUT/62_tap.txt"
sleep 6; pair "$OUT/62_chrome_6s"; top | tee "$OUT/62_top.txt"
adb logcat -d | grep -oE "dat=https://lichess\.org[^ ]*" | head -3 | tee "$OUT/62_intent_url.txt"
adb logcat -d | grep -oE "https://lichess\.org/oauth[^ \"]*" | head -3 | tee "$OUT/62_oauth_url.txt"
# get past Chrome's own first-run, then look at whatever page the app sent us to
tapf "$OUT/62_chrome_6s.xml" "Use without an account" || tapf "$OUT/62_chrome_6s.xml" "(?i)no thanks|not now|skip"
sleep 6; pair "$OUT/63_chrome_after"; top | tee "$OUT/63_top.txt"
tapf "$OUT/63_chrome_after.xml" "(?i)no thanks|not now|got it|continue" || echo "no sync dialog"
sleep 5; pair "$OUT/64_page"; top | tee "$OUT/64_top.txt"
# the signup form itself, so the account can be created deliberately next run
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/signup" >/dev/null 2>&1
sleep 10; pair "$OUT/70_signup"; top | tee "$OUT/70_top.txt"
adb shell uiautomator dump /sdcard/u2.xml >/dev/null 2>&1
adb shell cat /sdcard/u2.xml | grep -oE 'class="android.widget.EditText"[^>]*' | head -10 | tee "$OUT/70_edits.txt"
adb logcat -d | grep -iE "START u0|Displayed" | tail -20 | tee "$OUT/70_log.txt"
echo "== crash"; adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -10
cat "$OUT/70_signup.xml.txt"
