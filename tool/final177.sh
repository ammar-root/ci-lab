#!/bin/bash
# final175: the bar, the floating menu and the ten-row sheet, photographed in Arabic.
# icons, the sheet open with its dump, a switch row toggled, the sheet scrolled to its last rows,
# and the play screen again after the X.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
# exact content-desc, so "more" cannot land on the app bar's "More options"
tapdesc() {
  local c
  c=$(python3 - "$1" "$2" <<'PY'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='replace').read()
want = sys.argv[2]
best = None
for m in re.finditer(r'content-desc="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
    if m.group(1) == want:
        x1, y1, x2, y2 = (int(m.group(i)) for i in (2, 3, 4, 5))
        best = ((x1 + x2) // 2, (y1 + y2) // 2, x1, y1, x2, y2)
if best:
    print('%d %d' % (best[0], best[1]))
PY
)
  [ -n "$c" ] || { echo "no exact content-desc /$2/"; return 1; }
  echo "tap $c for desc $2"
  adb shell input tap $c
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
play() { adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white --es lang ar >/dev/null 2>&1; sleep 9; }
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
pair "$OUT/30_home_dark"
play
pair "$OUT/31_play_before"
echo "== settings, board and pieces, the theme list"
tapf "$OUT/30_home_dark.xml" 'Open menu' && sleep 4
pair "$OUT/32_menu"
tapf "$OUT/32_menu.xml" 'Settings' && sleep 5
pair "$OUT/33_settings"
tapf "$OUT/33_settings.xml" 'Board . pieces' && sleep 5
pair "$OUT/34_board"
tapf "$OUT/34_board.xml" 'General theme' && sleep 5
pair "$OUT/35_themes"
cat "$OUT/35_themes.xml.txt"
echo "== picking Light"
tapf "$OUT/35_themes.xml" '^Light$' && sleep 4
pair "$OUT/36_after_light"
cat "$OUT/36_after_light.xml.txt"
play
pair "$OUT/37_play_light"
echo "== picking Wooden"
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 8
pair "$OUT/38_home_again"
tapf "$OUT/38_home_again.xml" 'Open menu' && sleep 4
pair "$OUT/39_menu2"
tapf "$OUT/39_menu2.xml" 'Settings' && sleep 5
pair "$OUT/40_settings2"
tapf "$OUT/40_settings2.xml" 'Board . pieces' && sleep 5
pair "$OUT/41_board2"
tapf "$OUT/41_board2.xml" 'General theme' && sleep 5
pair "$OUT/42_themes2"
tapf "$OUT/42_themes2.xml" 'Wooden' && sleep 4
pair "$OUT/43_after_wooden"
play
pair "$OUT/44_play_wooden"
echo "== the menu and the sheet under the new theme"
adb shell input tap 78 190
sleep 3
pair "$OUT/45_menu_after"
adb shell input tap 1000 2100
sleep 2
tapdesc "$OUT/44_play_wooden.xml" 'more' && sleep 3
pair "$OUT/46_sheet_after"
adb logcat -d -s OnlineGameActivity:* | tail -20 > "$OUT/50_log.txt"
ls "$OUT"
