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

walk_theme() {
  local T=$1 i
  for i in 1 2 3; do
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
    sleep 7
    pair "$OUT/w0_home"
    tapf "$OUT/w0_home.xml" '^Settings$' || { echo "no Settings on home, pass $i"; continue; }
    sleep 6
    pair "$OUT/w1_settings"
    grep -q 'Board .*pieces' "$OUT/w1_settings.xml.txt" || { echo "settings not open, pass $i"; continue; }
    tapf "$OUT/w1_settings.xml" 'Board .*pieces' || continue
    sleep 6
    pair "$OUT/w2_board"
    grep -qi 'General theme' "$OUT/w2_board.xml.txt" || { echo "board screen not open, pass $i"; continue; }
    tapf "$OUT/w2_board.xml" 'General theme' || continue
    sleep 6
    pair "$OUT/w3_themes"
    grep -qi 'Liquid glass' "$OUT/w3_themes.xml.txt" || { echo "theme list not open, pass $i"; continue; }
    tapf "$OUT/w3_themes.xml" "^$T\$" || { echo "no row for $T"; continue; }
    sleep 5
    pair "$OUT/w4_after_$T"
    return 0
  done
  return 1
}

shots() {
  local tag=$1
  play
  pair "$OUT/${tag}_play"
  tapdesc "$OUT/${tag}_play.xml" 'Open menu' && sleep 3
  pair "$OUT/${tag}_menu"
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
  sleep 5
  play
  pair "$OUT/${tag}_play2"
  tapdesc "$OUT/${tag}_play2.xml" 'more' && sleep 3
  pair "$OUT/${tag}_sheet"
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
  sleep 4
}

echo "== switch to Liquid glass"
if walk_theme "Liquid glass"; then
  shots b_liquid
  adb logcat -d -s OnlineTheme:* | tail -30 > "$OUT/b_log.txt"; grep -E "own look" "$OUT/b_log.txt" | tail -2
else
  echo "could not reach the theme list"
fi

echo "== the app's own Board Themes picker"
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 7
pair "$OUT/c0_home"
tapf "$OUT/c0_home.xml" '^Settings$' && sleep 6
pair "$OUT/c1_settings"
tapf "$OUT/c1_settings.xml" 'Board .*pieces' && sleep 6
pair "$OUT/c2_board"
cat "$OUT/c2_board.xml.txt"
tapf "$OUT/c2_board.xml" 'Board Themes' && sleep 6
pair "$OUT/c3_boards"
cat "$OUT/c3_boards.xml.txt"
ROW=$(python3 - "$OUT/c3_boards.xml.txt" <<'PY2'
import re, sys
lines = [l for l in open(sys.argv[1], encoding='utf-8', errors='replace') if '[' in l]
rows = []
for l in lines:
    m = re.search(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', l)
    if not m: continue
    x1, y1, x2, y2 = map(int, m.groups())
    rows.append((y1, x1, y1, x2, y2, l.strip()))
rows.sort()
if len(rows) > 5:
    r = rows[5]
    print((r[1] + r[3]) // 2, (r[2] + r[4]) // 2)
PY2
)
echo "board row tap: $ROW"
[ -n "$ROW" ] && adb shell input tap $ROW && sleep 5
pair "$OUT/c4_after_pick"
cat "$OUT/c4_after_pick.xml.txt"
shots c_board
ls "$OUT"
