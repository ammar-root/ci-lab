#!/bin/bash
# final247: the profile after the icon pass, the streak fire photographed five times in a row so
# the movement is visible, and the Arabic frame.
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
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile ammar-cs --es lang en >/dev/null 2>&1
sleep 15
pair "$OUT/250_profile_en"
# the streak fire, five frames in a row
for i in 1 2 3 4 5 6; do adb exec-out screencap -p > "$OUT/251_flame_$i.png"; done
dump "$OUT/251_flame_dump.xml"

adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 9
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile hamouuth --es lang ar >/dev/null 2>&1
sleep 15
pair "$OUT/252_profile_ar"
python3 - "$OUT/252_profile_ar.xml.txt" <<'PY'
import re, sys
t = open(sys.argv[1], encoding='utf-8', errors='replace').read()
print('arabic lines:', len([l for l in t.splitlines() if re.search(r'[\u0600-\u06FF]', l)]))
for word in ('Stone', 'Legend', 'Rapid', 'Blitz', 'Bullet', '1.3K', ' days'):
    if word in t:
        print('still latin:', repr(word))
PY
adb logcat -d | grep -E "FATAL|AndroidRuntime" | tail -20 > "$OUT/253_log.txt"
