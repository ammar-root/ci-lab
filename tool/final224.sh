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
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 10
pair "$OUT/40_lobby"
adb shell input swipe 540 1900 540 1000 400; sleep 2
pair "$OUT/41_scrolled"
adb shell input swipe 540 700 540 2000 400; sleep 2
adb shell input swipe 540 700 540 2000 400; sleep 2
adb shell input tap 946 1457; sleep 3
pair "$OUT/42_sheet"
adb shell input tap 258 1606; sleep 1; adb shell input text 7; sleep 1
adb shell input keyevent 61; sleep 1; adb shell input text 2; sleep 1
pair "$OUT/43_custom_filled"
tapf "$OUT/43_custom_filled.xml" '^Use$' || tapf "$OUT/43_custom_filled.xml" 'Use'
sleep 3
pair "$OUT/44_after_custom"
adb shell input tap 126 222; sleep 3
pair "$OUT/45_profile"
adb shell input keyevent 4; sleep 2
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es lang ar >/dev/null 2>&1
sleep 8
pair "$OUT/46_lobby_ar"
adb shell input tap 954 222; sleep 3
pair "$OUT/47_profile_ar"
adb shell input keyevent 4; sleep 2
adb push "$D/test_bg.png" /data/local/tmp/bg.png >/dev/null 2>&1
adb shell "cp /data/local/tmp/bg.png /data/data/$PKG/files/online_background.img; chmod 644 /data/data/$PKG/files/online_background.img; chmod 755 /data/data/$PKG/files"
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 9
pair "$OUT/48_lobby_bg"
adb shell input tap 675 1018; sleep 3
pair "$OUT/49_play_settings"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis|ChessisOnlineLobby" | head -8 | tee "$OUT/70_crash.txt"
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview result --es color white >/dev/null 2>&1; sleep 9
pair "$OUT/50_result_en"
tapf "$OUT/50_result_en.xml" 'Game Review' || adb shell input tap 540 2230
sleep 14; pair "$OUT/52_after_a"
sleep 20; pair "$OUT/53_after_b"
adb shell dumpsys activity activities | grep -E "ActivityRecord|Hist #" | head -8 > "$OUT/72_stack_report.txt"
adb shell input keyevent 4; sleep 3; pair "$OUT/54_back_a"
adb shell dumpsys activity activities | grep -E "ActivityRecord|Hist #" | head -8 > "$OUT/73_stack_back.txt"
adb shell input keyevent 4; sleep 3; pair "$OUT/55_back_b"
adb shell dumpsys activity activities | grep -E "ActivityRecord|Hist #" | head -8 > "$OUT/74_stack_back2.txt"
