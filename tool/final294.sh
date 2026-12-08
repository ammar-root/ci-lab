#!/bin/bash
# final294: the glass look, repainted while sheets open on the app's own screens. The drawer is opened by a swipe from the
# left edge (the toolbar tap was landing on the status bar), then each screen is reached by its
# own row label, so every frame is a real screen.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"

dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"
  # The launcher can throw an ANR dialog over the app after an install; it eats every tap.
  if grep -q "isn.t responding" "$1.xml.txt"; then
    echo "anr dialog, clearing" | tee -a "$OUT/taps.txt"
    tapf "$1.xml" '^Wait$' || tapf "$1.xml" '^Close app$'; sleep 4
    adb exec-out screencap -p > "$1.png"; dump "$1.xml"
  fi
}
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }
home() { adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 10; }
dismiss() {
  local i
  for i in $(seq 1 10); do
    pair "$OUT/05_sheet"
    grep -q 'Analysis Board' "$OUT/05_sheet.xml.txt" && return 0
    grep -q '^a1,' "$OUT/05_sheet.xml.txt" && return 0
    tapf "$OUT/05_sheet.xml" '^Close$' && { sleep 5; continue; }
    tapf "$OUT/05_sheet.xml" 'CONTINUE' && { sleep 5; continue; }
    sleep 4
  done
}
open_drawer() {
  local y
  # if the drawer is already open (back from a row can leave it open), a tap would close it
  pair "$OUT/06_drawer"
  grep -q 'Analysis Board' "$OUT/06_drawer.xml.txt" && return 0
  adb shell input tap 87 2210; sleep 3
  pair "$OUT/06_drawer"
  grep -q 'Analysis Board' "$OUT/06_drawer.xml.txt" && return 0
  for y in 1000 1300 1600 700; do
    adb shell input swipe 40 $y 880 $y 250; sleep 3
    pair "$OUT/06_drawer"
    grep -q 'Analysis Board' "$OUT/06_drawer.xml.txt" && return 0
  done
  echo "DRAWER NOT OPEN" | tee -a "$OUT/taps.txt"; return 1
}
row() { open_drawer || return 1; tapf "$OUT/06_drawer.xml" "^$1\$"; }
back() { adb shell input keyevent 4; sleep 4; }

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell settings put global anr_show_background 0 >/dev/null 2>&1

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

home; dismiss; home; dismiss; pair "$OUT/50_home_night"
open_drawer && pair "$OUT/51_drawer_night"
row 'Settings' && { sleep 8; pair "$OUT/52_settings_night"; back; }
row 'Play Chess' && { sleep 10; pair "$OUT/53_newgame_night"; back; }
row 'Openings' && { sleep 8; pair "$OUT/54_openings_night"; back; }
row 'Analyze Game' && { sleep 10; pair "$OUT/55_analyze_night"; back; }
row 'Analysis Board' && { sleep 10; pair "$OUT/55_analysis_night"; back; }

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 8; pair "$OUT/56_themes_night"
tapf "$OUT/56_themes_night.xml" 'Liquid glass \(day\)' && { sleep 6; pair "$OUT/57_themes_day"; }

home; dismiss; pair "$OUT/60_home_day"
open_drawer && pair "$OUT/61_drawer_day"
row 'Settings' && { sleep 8; pair "$OUT/62_settings_day"; back; }
row 'Play Chess' && { sleep 10; pair "$OUT/63_newgame_day"; back; }
row 'Openings' && { sleep 8; pair "$OUT/64_openings_day"; back; }
row 'Analyze Game' && { sleep 10; pair "$OUT/67_analyze_day"; back; }

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.LiveVisionActivity" --es lang en >/dev/null 2>&1
sleep 2; pair "$OUT/65_live_working_en"
sleep 13; pair "$OUT/65_live_day_en"
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.LiveVisionActivity" --es lang ar >/dev/null 2>&1
sleep 2; pair "$OUT/66_live_working_ar"
sleep 13; pair "$OUT/66_live_day_ar"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "Skins|SkinsBG|OnlineTheme" "$OUT/logcat_full.txt" | tail -120 > "$OUT/logcat_skin.txt"
grep -c "painted MainActivity" "$OUT/logcat_skin.txt"
tail -30 "$OUT/logcat_skin.txt"
