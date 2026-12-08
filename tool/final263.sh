#!/bin/bash
# final263: the streak fire at five stages - 3, 10, 20, 30 and 1000 days - four frames each, so the
# movement and the change of hue and size with the days are both visible.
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
stage() {
  local days=$1
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 7
  adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile ammar-cs --es lang en --es streak "$days" >/dev/null 2>&1
  sleep 12
  pair "$OUT/280_badge_${days}"
}
for d in 3 20 100 400 1000; do stage $d; done
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 7
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile hamouuth --es lang ar --es streak 400 >/dev/null 2>&1
sleep 13
pair "$OUT/281_badge_ar_400"
