#!/bin/bash
# final289: the glass look across the app's own screens, night then day. Drives the drawer by its
# own row labels, so each frame is a real screen rather than a guess.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"

dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }
clear_sheet() {
  local i
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    grep -q '^Settings' "$OUT/10_first.xml.txt" && { echo "onboard ok"; return 0; }
    grep -q 'Updating to' "$OUT/10_first.xml.txt" && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Close' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'CONTINUE' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Beginner' && { sleep 6; continue; }
    sleep 5
  done
}
open_drawer() {
  adb shell input tap 60 170; sleep 3
  pair "$OUT/20_drawer"
  grep -q 'Analysis Board' "$OUT/20_drawer.xml.txt" || { adb shell input tap 90 190; sleep 3; pair "$OUT/20_drawer"; }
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

home() { adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 12; }

home; clear_sheet; home; pair "$OUT/50_home_night"
open_drawer; pair "$OUT/51_drawer_night"
tapf "$OUT/20_drawer.xml" '^Settings$' && { sleep 8; pair "$OUT/52_settings_night"; adb shell input keyevent 4; sleep 4; }
open_drawer; tapf "$OUT/20_drawer.xml" '^Play Chess$' && { sleep 10; pair "$OUT/53_newgame_night"; adb shell input keyevent 4; sleep 4; }
open_drawer; tapf "$OUT/20_drawer.xml" '^Openings$' && { sleep 8; pair "$OUT/54_openings_night"; adb shell input keyevent 4; sleep 4; }
open_drawer; tapf "$OUT/20_drawer.xml" '^Analysis Board$' && { sleep 10; pair "$OUT/55_analysis_night"; adb shell input keyevent 4; sleep 4; }

# daylight twin
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 8; pair "$OUT/56_themes_night"
tapf "$OUT/56_themes_night.xml" 'Liquid glass \(day\)' && { sleep 6; pair "$OUT/57_themes_day"; }
home; pair "$OUT/60_home_day"
open_drawer; pair "$OUT/61_drawer_day"
tapf "$OUT/20_drawer.xml" '^Settings$' && { sleep 8; pair "$OUT/62_settings_day"; adb shell input keyevent 4; sleep 4; }
open_drawer; tapf "$OUT/20_drawer.xml" '^Play Chess$' && { sleep 10; pair "$OUT/63_newgame_day"; adb shell input keyevent 4; sleep 4; }

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.LiveVisionActivity" --es lang en >/dev/null 2>&1
sleep 14; pair "$OUT/64_live_day"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "Skins|OnlineTheme|ChessisGlass" "$OUT/logcat_full.txt" | tail -100 > "$OUT/logcat_skin.txt"
tail -40 "$OUT/logcat_skin.txt"
