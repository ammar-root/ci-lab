#!/bin/bash
# final257: the profile screen in Arabic and English with the file's own characters drawn from the
# bundled symbol font, and the header pieces at a fifth of the width, dimmer.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
clear_sheet() {
  local i
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    grep -q '^Settings' "$OUT/10_first.xml.txt" && { echo "onboard: home reached on pass $i"; return 0; }
    grep -q 'Updating to' "$OUT/10_first.xml.txt" && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Close' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'CONTINUE' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Beginner' && { sleep 6; continue; }
    sleep 5
  done
}
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 25
clear_sheet
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 9
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile hamouuth --es lang ar >/dev/null 2>&1
sleep 16
pair "$OUT/250_profile_ar"
adb shell input swipe 540 1900 540 1100 400; sleep 2
pair "$OUT/252_profile_ar_stats"
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 9
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile ammar-cs --es lang en >/dev/null 2>&1
sleep 16
pair "$OUT/251_profile_en"
adb shell input swipe 540 1900 540 1100 400; sleep 2
pair "$OUT/253_profile_en_stats"
python3 - "$OUT/250_profile_ar.xml.txt" "$OUT/251_profile_en.xml.txt" <<'PY'
import re, sys
for p in sys.argv[1:]:
    t = open(p, encoding='utf-8', errors='replace').read()
    print('==', p.split('/')[-1])
    print('  arabic lines:', len([l for l in t.splitlines() if re.search(r'[\u0600-\u06FF]', l)]))
    for sym, name in (('\u2709', 'envelope U+2709'), ('\u2659', 'pawn U+2659'), ('\uFF0B', 'plus U+FF0B')):
        if sym in t:
            print('  has', name)
    if '\U0001F4E9' in t or '\U0001F464' in t:
        print('  STILL EMOJI')
PY
stage() {
  local days=$1
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 7
  adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile ammar-cs --es lang en --es streak "$days" >/dev/null 2>&1
  sleep 13
  pair "$OUT/270_streak_${days}_0"
  sleep 1; pair "$OUT/270_streak_${days}_1"
  sleep 1; pair "$OUT/270_streak_${days}_2"
  sleep 1; pair "$OUT/270_streak_${days}_3"
}
stage 3
stage 1000
