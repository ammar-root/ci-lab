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
prefs() {
  echo "--- prefs $1"
  adb shell "ls /data/data/$PKG/shared_prefs/ 2>/dev/null" | tr -d '\r' | while read -r f; do
    [ -n "$f" ] || continue
    echo "=== $f"
    adb shell "cat /data/data/$PKG/shared_prefs/$f" 2>/dev/null | tr -d '\r'
    echo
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
prefs baseline > "$OUT/00_prefs_baseline.txt"
cat "$OUT/00_prefs_baseline.txt"

nav_theme() {
  local i
  for i in 1 2 3 4; do
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
    sleep 7
    pair "$OUT/10_home"
    tapf "$OUT/10_home.xml" 'Open menu' || continue
    sleep 4
    pair "$OUT/11_menu"
    tapf "$OUT/11_menu.xml" 'Settings' || continue
    sleep 6
    pair "$OUT/12_settings"
    grep -q 'Board .*pieces' "$OUT/12_settings.xml.txt" || continue
    tapf "$OUT/12_settings.xml" 'Board .*pieces' || continue
    sleep 6
    pair "$OUT/13_board"
    grep -qi 'General theme' "$OUT/13_board.xml.txt" || continue
    tapf "$OUT/13_board.xml" 'General theme' || continue
    sleep 6
    pair "$OUT/14_themes"
    grep -qi 'Liquid glass' "$OUT/14_themes.xml.txt" && return 0
  done
  return 1
}

if nav_theme; then
  for t in Light Dark Wooden 'Liquid glass' 'Classic iOS'; do
    pair "$OUT/20_list_$t"
    echo "== tap $t"
    tapf "$OUT/20_list_$t.xml" "^$t\$" || { echo "no row for $t"; continue; }
    sleep 5
    pair "$OUT/21_after_$t"
    prefs "$t" > "$OUT/22_prefs_$t.txt"
    cat "$OUT/22_prefs_$t.txt"
  done
fi
adb logcat -d | grep -iE 'OnlineTheme|Skins' | tail -20 > "$OUT/30_theme_log.txt"
cat "$OUT/30_theme_log.txt"
ls "$OUT"
