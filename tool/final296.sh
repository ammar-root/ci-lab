#!/bin/bash
# final296: probe the app's own board-colour dialog, so its 25 theme colours can be read from the
# app itself instead of guessed. Dumps the screens and the preference file it writes.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
PREFS=/data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml

dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
pair "$OUT/80_home"
tapf "$OUT/80_home.xml" '^Close$'; sleep 4
adb shell input tap 87 2210; sleep 3
pair "$OUT/81_drawer"
tapf "$OUT/81_drawer.xml" '^Settings$' && { sleep 8; pair "$OUT/82_settings"; }
tapf "$OUT/82_settings.xml" '^Board & pieces$' && { sleep 8; pair "$OUT/83_board_pieces"; }
# whatever carries the board colour list, dump it raw so its ids are visible
grep -o 'resource-id="[^"]*"' "$OUT/83_board_pieces.xml" | sort -u > "$OUT/83_ids.txt"
head -40 "$OUT/83_ids.txt"
adb shell cat "$PREFS" > "$OUT/prefs_before.xml" 2>/dev/null
# tap the first board-colour card if the list is on this screen
tapf "$OUT/83_board_pieces.xml" 'Green|Brown|Wood|Blue|Purple|Marble' ; sleep 4
pair "$OUT/84_after_tap"
adb shell cat "$PREFS" > "$OUT/prefs_after.xml" 2>/dev/null
echo "== prefs before"; grep -o 'name="[^"]*" value="[^"]*"' "$OUT/prefs_before.xml" | head -20
echo "== prefs after"; grep -o 'name="[^"]*" value="[^"]*"' "$OUT/prefs_after.xml" | head -30
adb logcat -d > "$OUT/logcat_full.txt" 2>&1
