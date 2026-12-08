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

nav_theme() {
  local i tag
  tag=$1
  for i in 1 2 3 4; do
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
    sleep 7
    pair "$OUT/${tag}_0home"
    tapf "$OUT/${tag}_0home.xml" 'Open menu' || { echo "pass $i: no menu button"; continue; }
    sleep 4
    pair "$OUT/${tag}_1menu"
    grep -q 'Settings' "$OUT/${tag}_1menu.xml.txt" || { echo "pass $i: menu not open"; continue; }
    tapf "$OUT/${tag}_1menu.xml" 'Settings' || { echo "pass $i: no Settings row"; continue; }
    sleep 6
    pair "$OUT/${tag}_2settings"
    grep -q 'Board .*pieces' "$OUT/${tag}_2settings.xml.txt" || { echo "pass $i: settings not open"; continue; }
    tapf "$OUT/${tag}_2settings.xml" 'Board .*pieces' || { echo "pass $i: no Board row"; continue; }
    sleep 6
    pair "$OUT/${tag}_3board"
    cat "$OUT/${tag}_3board.xml.txt"
    grep -qi 'General theme' "$OUT/${tag}_3board.xml.txt" || { echo "pass $i: board screen not open"; continue; }
    tapf "$OUT/${tag}_3board.xml" 'General theme' || { echo "pass $i: no theme row"; continue; }
    sleep 6
    pair "$OUT/${tag}_4themes"
    cat "$OUT/${tag}_4themes.xml.txt"
    grep -qi 'Liquid glass' "$OUT/${tag}_4themes.xml.txt" && { echo "theme list open on pass $i"; return 0; }
    echo "pass $i: theme list not open"
  done
  return 1
}

echo "== 1. the play screen as shipped (dark)"
play
pair "$OUT/20_play_dark"
adb shell input tap 78 190 >/dev/null 2>&1
sleep 3
pair "$OUT/21_menu_dark"
adb shell input tap 1000 2100 >/dev/null 2>&1
sleep 2
tapdesc "$OUT/20_play_dark.xml" 'more' && sleep 3
pair "$OUT/22_sheet_dark"

echo "== 2. Light"
nav_theme t_light && { tapf "$OUT/t_light_4themes.xml" 'Light' && sleep 5; pair "$OUT/30_picked_light"; cat "$OUT/30_picked_light.xml.txt"; play; pair "$OUT/31_play_light"; adb shell input tap 78 190 >/dev/null 2>&1; sleep 3; pair "$OUT/32_menu_light"; adb shell input tap 1000 2100 >/dev/null 2>&1; sleep 2; tapdesc "$OUT/31_play_light.xml" 'more' && sleep 3; pair "$OUT/33_sheet_light"; }

echo "== 3. Wooden"
nav_theme t_wood && { tapf "$OUT/t_wood_4themes.xml" 'Wooden' && sleep 5; pair "$OUT/40_picked_wood"; cat "$OUT/40_picked_wood.xml.txt"; play; pair "$OUT/41_play_wood"; }

echo "== 4. back to Dark"
nav_theme t_dark && { tapf "$OUT/t_dark_4themes.xml" 'Dark' && sleep 5; pair "$OUT/50_picked_dark"; play; pair "$OUT/51_play_dark_back"; }

adb logcat -d -s OnlineGameActivity:* | tail -20 > "$OUT/60_log.txt"
ls "$OUT"
