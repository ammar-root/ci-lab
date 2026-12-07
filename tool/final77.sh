#!/bin/bash
# final62: preview62 - a server move in, and the user's own move read out - the online host, now that the controller's real birth time is known.
# Opens the app's own screen, walks the app's own taps into a game, then lets the bridge set the
# app's own mode and put a Lichess move on the app's own board.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
# the no-game test: the board is used as a board, and no game is ever started
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1; sleep 16
dump "$OUT/10_home.xml"; shot "$OUT/10_home.png"
# the app stacks first-run sheets: board style, then level. Close them all, one at a time,
# and stop as soon as nothing of the sort is on screen.
for i in 1 2 3 4 5; do
  dump "$OUT/1${i}_sheet.xml"
  if grep -q 'id/tvTitle' "$OUT/1${i}_sheet.xml"; then
    tapf "$OUT/1${i}_sheet.xml" '^(CONTINUE|Continue|Close)$' && sleep 3
  else
    break
  fi
done
dump "$OUT/20_board.xml"; shot "$OUT/20_board.png"
grep -o 'resource-id="[^"]*"' "$OUT/20_board.xml" | sort -u > "$OUT/20_ids.txt"
sleep 40
dump "$OUT/41_later.xml"; shot "$OUT/41_later.png"
adb pull /sdcard/Android/data/$PKG/files/engine.trace "$OUT/engine.trace" > "$OUT/pull_trace.log" 2>&1
gzip -9 -f "$OUT/engine.trace" 2>/dev/null
echo "== bridge log"
adb logcat -d -s ChessisOnline:V '*:S' | tail -400
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -20
cat "$OUT/41_later.xml.txt"
