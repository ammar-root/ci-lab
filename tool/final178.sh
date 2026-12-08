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
adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 25
clear_sheet
sleep 2
pair "$OUT/20_home"
echo "== the Live module's own screen"
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" >/dev/null 2>&1
sleep 10
pair "$OUT/30_live"
cat "$OUT/30_live.xml.txt"
echo "== the Live settings screen"
adb shell am start -n "$PKG/com.chessis.live.android.LiveSettingsActivity" >/dev/null 2>&1
sleep 8
pair "$OUT/31_live_settings"
cat "$OUT/31_live_settings.xml.txt"
echo "== the Chess Helper embed"
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.livechess.LiveChessActivity" >/dev/null 2>&1
sleep 12
pair "$OUT/32_helper"
cat "$OUT/32_helper.xml.txt"
sleep 10
pair "$OUT/33_helper_after_wait"
adb logcat -d | grep -iE "cloudflare|challenge|webview|chess.com|LiveChess|Exception|error" | tail -30 > "$OUT/40_helper_log.txt"
cat "$OUT/40_helper_log.txt"
echo "== the Live module's rows, tapped one at a time"
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" >/dev/null 2>&1
sleep 8
pair "$OUT/50_live_again"
for i in 1 2 3 4; do
  ROW=$(sed -n "${i}p" "$OUT/50_live_again.xml.txt")
  c=$(printf '%s\n' "$ROW" | sed -nE 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1 \2 \3 \4/p')
  [ -n "$c" ] || continue
  set -- $c
  echo "tap row $i: $ROW"
  adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 ))
  sleep 6
  pair "$OUT/51_row$i"
  adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" >/dev/null 2>&1
  sleep 5
  pair "$OUT/52_back$i"
done
ls "$OUT"
