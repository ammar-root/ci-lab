#!/bin/bash
# final96: create the Lichess test account in the emulator's Chrome, dialogs first, page settled
OUT="$PWD/out"; mkdir -p "$OUT"
D="$(dirname "$0")"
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
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell am force-stop com.android.chrome >/dev/null 2>&1
sleep 2
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/signup" >/dev/null 2>&1
sleep 20; pair "$OUT/10_first"; top | tee "$OUT/10_top.txt"
for n in 1 2 3 4; do
  if grep -qE "Use without an account|No thanks|Continue|Turn on sync|got it|Accept" "$OUT/10_first.xml"; then
    tapf "$OUT/10_first.xml" "Use without an account" >/dev/null 2>&1 || tapf "$OUT/10_first.xml" "(?i)no thanks|not now|got it|continue" >/dev/null 2>&1 || true
    sleep 8; pair "$OUT/10_first"
  else break; fi
done
sleep 5; pair "$OUT/20_signup"; top | tee "$OUT/20_top.txt"
python3 "$D/ui_fields.py" "$OUT/20_signup.xml" | tee "$OUT/20_fields.txt"
USER="chessistest$(tr -dc 'a-z0-9' </dev/urandom | head -c 6)"
PW="$(tr -dc 'A-Za-z0-9' </dev/urandom | head -c 20)"
echo "username $USER"
fill_idx "$OUT/20_signup.xml" 0 "$USER" | tee "$OUT/21_fill.txt"
pair "$OUT/21_filled"
fill_idx "$OUT/21_filled.xml" 1 "$PW" | tee -a "$OUT/21_fill.txt"
pair "$OUT/22_filled"
python3 "$D/ui_fields.py" "$OUT/22_filled.xml" | tee "$OUT/22_fields.txt"
tapf "$OUT/22_filled.xml" "(?i)register|sign ?up|create" || tapf "$OUT/22_filled.xml" "^Register$"
sleep 20; pair "$OUT/30_after_submit"; top | tee "$OUT/30_top.txt"
grep -iE "verif|human|challenge|captcha|wrong|taken|error" "$OUT/30_after_submit.xml.txt" | head -10 | tee "$OUT/30_signals.txt"
cat "$OUT/30_after_submit.xml.txt" | head -25
