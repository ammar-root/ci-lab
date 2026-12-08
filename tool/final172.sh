#!/bin/bash
# final172: the three-dot list's labels, then the app's own General theme: the settings path, the
# theme list, every shared preference file before and after, and the play screen again afterwards.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
prefs() {
  adb root >/dev/null 2>&1
  for f in $(adb shell ls /data/data/$PKG/shared_prefs/ 2>/dev/null | tr -d '\r'); do
    echo "--- $f"; adb shell cat /data/data/$PKG/shared_prefs/$f 2>/dev/null
  done > "$1"
  wc -l "$1"
}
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
sleep 2
pair "$OUT/20_home"
echo "== the three-dot labels on the play screen"
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white >/dev/null 2>&1
sleep 10
pair "$OUT/30_play_before"
tapf "$OUT/30_play_before.xml" 'More options' && sleep 3
pair "$OUT/31_menu"
cat "$OUT/31_menu.xml.txt"
echo "== home again through the drawer"
tapf "$OUT/31_menu.xml" 'More options' && sleep 2
tapf "$OUT/30_play_before.xml" 'Open menu' && sleep 3
pair "$OUT/32_drawer"
tapf "$OUT/32_drawer.xml" 'Home' && sleep 8
pair "$OUT/33_home"
echo "== settings, board and pieces"
tapf "$OUT/33_home.xml" 'Open menu' && sleep 4
pair "$OUT/34_menu"
tapf "$OUT/34_menu.xml" 'Settings' && sleep 5
pair "$OUT/35_settings"
tapf "$OUT/35_settings.xml" 'Board .*pieces' && sleep 5
pair "$OUT/36_board"
cat "$OUT/36_board.xml.txt"
echo "== preferences before the theme list"
prefs "$OUT/37_prefs_before.txt"
echo "== the general theme list"
tapf "$OUT/36_board.xml" 'General theme' && sleep 5
pair "$OUT/38_general"
cat "$OUT/38_general.xml.txt"
echo "== preferences with the list open"
prefs "$OUT/39_prefs_list.txt"
echo "== taking the last row in the list"
LAST=$(tail -1 "$OUT/38_general.xml.txt")
echo "last row: $LAST"
c=$(printf '%s\n' "$LAST" | sed -nE 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1 \2 \3 \4/p')
if [ -n "$c" ]; then set -- $c; adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); fi
sleep 5
pair "$OUT/40_after_pick"
cat "$OUT/40_after_pick.xml.txt" | head -20
echo "== preferences after picking"
prefs "$OUT/41_prefs_after.txt"
echo "== the play screen again"
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white >/dev/null 2>&1
sleep 10
pair "$OUT/50_play_after"
adb logcat -d -s OnlineTheme:V Skins:V ChessisOnlineGame:V '*:S' | tail -25 > "$OUT/60_log.txt" 2>&1
cat "$OUT/60_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
