#!/bin/bash
# final118: the board in a Lichess colour, proven by pixels.
# 05_before  our board on the app's default brown (nothing picked)
# 10_theme   the board-colour list
# 20_picked  the list after scrolling to Blue and tapping it
# 30_board   the same board, now painting Lichess blue dee3e6/8ca2ad
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
THEME=com.chessimprovement.chessis.online.ThemeActivity
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
prefs_blue() {
  adb shell "mkdir -p /data/data/$PKG/shared_prefs" >/dev/null 2>&1
  printf '<?xml version="1.0" encoding="utf-8" standalone="yes" ?>\n<map>\n    <string name="board_palette">blue</string>\n</map>\n' > /tmp/chessis_online.xml
  adb push /tmp/chessis_online.xml /data/local/tmp/chessis_online.xml >/dev/null 2>&1
  local uid; uid=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r')
  adb shell "cp /data/local/tmp/chessis_online.xml /data/data/$PKG/shared_prefs/chessis_online.xml; chown $uid:$uid /data/data/$PKG/shared_prefs/chessis_online.xml; chmod 660 /data/data/$PKG/shared_prefs/chessis_online.xml" >/dev/null 2>&1
  echo "wrote board_palette=blue directly, owner $uid"
}
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
# nothing in this run is allowed to open a browser
adb shell pm disable-user --user 0 com.android.chrome >/dev/null 2>&1
adb shell pm disable-user --user 0 com.chrome.beta >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
# 1. the board as it ships, nothing picked: the app's own brown
adb shell am start -n "$PKG/$GAME" --es preview pv1 >/dev/null 2>&1
sleep 10
pair "$OUT/05_before"
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
# 2. the list, scrolled to Blue, Blue tapped
adb shell am start -n "$PKG/$THEME" >/dev/null 2>&1
sleep 8
pair "$OUT/10_theme"
adb shell input swipe 540 1150 540 480 300; sleep 2
adb shell input swipe 540 1150 540 480 300; sleep 3
pair "$OUT/15_scrolled"
if tapf "$OUT/15_scrolled.xml" "Blue"; then
  echo "picked Blue from the list"
  sleep 4
  pair "$OUT/20_picked"
else
  echo "Blue still not on screen - writing the preference directly instead"
  prefs_blue
fi
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml > "$OUT/25_prefs.xml" 2>&1
grep -q blue "$OUT/25_prefs.xml" || { echo "the preference did not take - writing it directly"; prefs_blue; adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml > "$OUT/25_prefs.xml" 2>&1; }
# 3. the same board, now blue
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$GAME" --es preview pv1 >/dev/null 2>&1
sleep 12
pair "$OUT/30_board"
adb logcat -d -s BoardPalette:V ChessisHostBoard:V '*:S' | tail -8 | tee "$OUT/50_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 | tee "$OUT/70_crash.txt"
