#!/bin/bash
# final288: the glass token pass, first look. The app's own home screen and our screens, night and
# day, so the token binding can be judged from frames before the full set is built.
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

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 22
clear_sheet
pair "$OUT/40_home_night"

# our own screens read the same tokens
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 8
pair "$OUT/41_themes_night"

# pick the daylight twin, then look at the app's own home again
tapf "$OUT/41_themes_night.xml" 'Liquid Glass \(day\)' && { sleep 6; pair "$OUT/42_themes_day"; }
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
pair "$OUT/43_home_day"

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.LiveVisionActivity" --es lang en >/dev/null 2>&1
sleep 14
pair "$OUT/44_live_day"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "Skins|OnlineTheme|ChessisGlass" "$OUT/logcat_full.txt" | tail -80 > "$OUT/logcat_skin.txt"
cat "$OUT/logcat_skin.txt"
