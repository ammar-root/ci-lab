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

echo "== the board before"
play
pair "$OUT/a_play"

pref() { adb shell "cat /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml" 2>/dev/null | tr -d '\r' | grep -E 'pr_board_color' | tr -s ' '; }
findcolour() {
  python3 - "$1" "$2" <<'PY'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='replace').read()
want = sys.argv[2].strip().lower()
best = None
for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
    if m.group(1).strip().lower() != want:
        continue
    x1, y1, x2, y2 = (int(m.group(i)) for i in (2, 3, 4, 5))
    if 2000 <= y1 <= 2320 and (best is None or y1 > best[1]):
        best = (x1, y1, x2, y2)
if best:
    print('%d %d' % ((best[0] + best[2]) // 2, (best[1] + best[3]) // 2))
PY
}
reach() {
  local name="$1" tag="$2" dir="$3" try c
  for try in 1 2 3 4 5 6 7; do
    c=$(findcolour "$OUT/${tag}_picker.xml" "$name")
    [ -n "$c" ] && { echo "$c"; return 0; }
    if [ "$dir" = "left" ]; then
      adb shell input swipe 900 2160 500 2160 400 >/dev/null 2>&1
    else
      adb shell input swipe 500 2160 900 2160 400 >/dev/null 2>&1
    fi
    sleep 3
    pair "$OUT/${tag}_picker"
  done
  return 1
}
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 8
clear_sheet
sleep 2
pair "$OUT/a_home"
tapf "$OUT/a_home.xml" '^Settings$' && sleep 6
pair "$OUT/b_settings"
tapf "$OUT/b_settings.xml" 'Board .*pieces' && sleep 6
pair "$OUT/c_board"
tapf "$OUT/c_board.xml" 'Board Themes' && sleep 6
pair "$OUT/d_picker"

echo "== stone, with the preference checked"
ok=0
for attempt in 1 2 3; do
  c=$(reach stone d left) || { echo "no stone tile"; break; }
  echo "tap $c for stone"
  adb shell input tap $c
  sleep 4
  pair "$OUT/f_stone_picked"
  echo "== stone -> $(pref)"
  if pref | grep -q '>stone<'; then ok=1; break; fi
  adb shell input swipe 900 2160 700 2160 300 >/dev/null 2>&1
  sleep 2
  pair "$OUT/d_picker"
done
if [ "$ok" = "1" ]; then
  tapf "$OUT/f_stone_picked.xml" '^Close$' && sleep 3
  play
  pair "$OUT/g_stone_play"
  adb logcat -d -s ChessisHostBoard:* | grep -E "board colour" | tail -1
else
  echo "stone never landed in the preference"
fi
ls "$OUT"
