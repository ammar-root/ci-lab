#!/bin/bash
# final167: what the app's own "General theme" is made of. Opens Settings -> Board & pieces,
# photographs the page, opens the General theme list and photographs it, and dumps every shared
# preference file before and after so the key and the values behind the setting are known exactly.
# Then the play screen, to see which colours it currently takes.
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
echo "== settings"
tapf "$OUT/20_home.xml" 'Open menu' && sleep 4
pair "$OUT/21_menu"
tapf "$OUT/21_menu.xml" 'Settings' && sleep 5
pair "$OUT/22_settings"
cat "$OUT/22_settings.xml.txt"
echo "== board and pieces"
tapf "$OUT/22_settings.xml" 'Board & pieces' && sleep 5
pair "$OUT/23_board"
cat "$OUT/23_board.xml.txt"
echo "== preferences before"
prefs "$OUT/24_prefs_before.txt"
echo "== the general theme list"
tapf "$OUT/23_board.xml" 'General theme' && sleep 5
pair "$OUT/25_general"
cat "$OUT/25_general.xml.txt"
echo "== preferences with the list open"
prefs "$OUT/26_prefs_list.txt"
echo "== the play screen as it stands"
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white > "$OUT/launch.log" 2>&1
sleep 10
pair "$OUT/50_play"
adb logcat -d -s ChessisOnlineGame:V OnlineTheme:V Skins:V '*:S' | tail -20 > "$OUT/60_log.txt" 2>&1
cat "$OUT/60_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
