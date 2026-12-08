#!/bin/bash
# final170: each while-playing switch on and off, and the whole board beside the evaluation bar.
# pre-move is shown by making one move and then trying a second while it is the opponent's turn:
# with pre-move on it is queued, with it off nothing happens. The evaluation bar is shown on, with
# the board whole beside it, then off. No assistance hides the bar and greys its control.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
drag() { echo "drag $1,$2 -> $3,$4"; adb shell input swipe $1 $2 $3 $4 400; }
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
sleep 20
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white > "$OUT/launch.log" 2>&1
sleep 10
echo "== everything off"
pair "$OUT/40_off"
echo "== the evaluation bar on, the board whole beside it"
tapf "$OUT/40_off.xml" 'evaluation bar' && sleep 5
pair "$OUT/41_eval_on"
echo "== and off again"
tapf "$OUT/41_eval_on.xml" 'evaluation bar' && sleep 4
pair "$OUT/42_eval_off"
echo "== no assistance on: the bar cannot show and its control greys"
tapf "$OUT/42_eval_off.xml" 'no assistance' && sleep 4
pair "$OUT/43_noassist_on"
echo "== with no assistance on, the evaluation control still barred"
tapf "$OUT/43_noassist_on.xml" 'evaluation bar' && sleep 4
pair "$OUT/44_noassist_eval_tap"
echo "== no assistance off again"
tapf "$OUT/44_noassist_eval_tap.xml" 'no assistance' && sleep 4
pair "$OUT/45_noassist_off"
echo "== pre-move on, one move, then a second move while it is the opponent's turn"
tapf "$OUT/45_noassist_off.xml" 'pre-move' && sleep 3
pair "$OUT/46_premove_on"
drag 632 1563 632 1314
sleep 3
pair "$OUT/47_firstmove"
drag 507 1563 507 1314
sleep 3
pair "$OUT/48_queued"
echo "== pre-move off, and the same kind of move again"
tapf "$OUT/48_queued.xml" 'pre-move' && sleep 3
pair "$OUT/49_premove_off"
drag 507 1314 507 1065
sleep 3
pair "$OUT/50_notqueued"
echo "== every frame's hash"
md5sum "$OUT"/4*.png "$OUT"/50_notqueued.png | sed "s#$OUT/##"
echo "== the switches the screen wrote"
adb logcat -d -s ChessisOnlineGame:V GameEvalBar:V '*:S' | grep -E "switch |eval bar" | tail -20 > "$OUT/60_switches.txt" 2>&1
cat "$OUT/60_switches.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
