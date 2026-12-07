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
kill_launcher
adb logcat -c
adb shell am start -n "$PKG/$HOST" --ez host true >/dev/null 2>&1; sleep 10
dump "$OUT/10_home.xml"; shot "$OUT/10_home.png"
# the first-run board style sheet
tapf "$OUT/10_home.xml" '^Close$' && sleep 3
dump "$OUT/11_home.xml"
# a level sheet, if the app puts one up
for i in 1 2 3; do
  tapf "$OUT/11_home.xml" '^(Intermediate|متوسط)$' && { sleep 4; dump "$OUT/11_home.xml"; continue; }
  break
done
# the drawer, then Play
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/20_drawer.xml"
tapf "$OUT/20_drawer.xml" '^(Play chess|Play|شطرنج)$' && { sleep 12; dump "$OUT/30_play.xml"; shot "$OUT/30_play.png"; }
for i in 1 2 3 4 5 6; do
  tapf "$OUT/30_play.xml" '^(ACCEPT CHALLENGE|Accept|قبول)$' && { sleep 12; }
  tapf "$OUT/30_play.xml" '^(Play as white|Play as black)$' && { sleep 8; }
  dump "$OUT/30_play.xml"
  grep -q "the app's own game id" "$OUT/30_play.xml.txt" 2>/dev/null && break
done
sleep 10
# a legal move for the side we are playing: e7-e5, tapped on the app's own board
adb shell input tap 472 1461; sleep 1; adb shell input tap 472 1191; sleep 4
dump "$OUT/40_game.xml"; shot "$OUT/40_game.png"
# give the board time to be written to by anyone, so a foreign write shows up
sleep 25
dump "$OUT/41_later.xml"; shot "$OUT/41_later.png"
# the method trace the host wrote around the window, if it opened one
adb pull /sdcard/Android/data/$PKG/files/engine.trace "$OUT/engine.trace" > "$OUT/pull_trace.log" 2>&1
ls -l "$OUT/engine.trace" 2>/dev/null
gzip -9 -f "$OUT/engine.trace" 2>/dev/null
ls -l "$OUT/engine.trace.gz" 2>/dev/null
echo "== bridge log"
adb logcat -d -s ChessisOnline:V '*:S' | tail -400
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -20
echo "== game texts"
cat "$OUT/40_game.xml.txt"
