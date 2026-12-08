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

tapcolor() {
  local c
  c=$(python3 - "$1" "$2" <<'PY'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='replace').read()
want = sys.argv[2].lower()
best = None
for m in re.finditer(r'text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
    if m.group(1).strip().lower() == want:
        b = tuple(int(m.group(i)) for i in (2, 3, 4, 5))
        if best is None or b[1] > best[1]:
            best = b
if best:
    print('%d %d bounds=%s' % ((best[0]+best[2])//2, (best[1]+best[3])//2, best))
PY
)
  [ -n "$c" ] || { echo "no colour tile $2"; return 1; }
  echo "tap $c for colour $2"
  adb shell input tap ${c%% bounds=*}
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
pref() { adb shell "cat /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml" 2>/dev/null | tr -d '\r' | grep -E 'pr_board_color|pr_board_pieces' | tr -s ' '; }
pair "$OUT/c0_home"
tapf "$OUT/c0_home.xml" '^Settings$' && sleep 6
pair "$OUT/c1_settings"
tapf "$OUT/c1_settings.xml" 'Board .*pieces' && sleep 6
pair "$OUT/c2_board"
tapf "$OUT/c2_board.xml" 'Board Themes' && sleep 6
pair "$OUT/c3_boards"
echo "== colour row as first seen"
grep -E '^[a-z ]+ \| \[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]' "$OUT/c3_boards.xml.txt" | awk -F'[][, ]+' '$3>1900'
for T in default green orange wood oak; do
  tapcolor "$OUT/c3_boards.xml" "$T" || continue
  sleep 4
  pair "$OUT/col_${T}"
  echo "== $T -> $(pref)"
done
adb shell input swipe 950 2160 120 2160 500 >/dev/null 2>&1
sleep 4
pair "$OUT/c4_row2"
echo "== colour row after scrolling"
grep -E '^[a-z ]+ \| \[[0-9]+,[0-9]+\]\[[0-9]+,[0-9]+\]' "$OUT/c4_row2.xml.txt" | awk -F'[][, ]+' '$3>1900'
for T in greyblue midnight blue purple; do
  tapcolor "$OUT/c4_row2.xml" "$T" || continue
  sleep 4
  pair "$OUT/col2_${T}"
  echo "== $T -> $(pref)"
done
ls "$OUT"
