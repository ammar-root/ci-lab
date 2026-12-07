#!/bin/bash
# final44: preview56 - the online host. The app's own game screen, its own mode field set to a
# value that matches none of its three, and one move put on its own board from Lichess's server.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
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
adb shell am start -n "$PKG/$HOST" --ez host true >/dev/null 2>&1; sleep 14
dump "$OUT/20_host.xml"; shot "$OUT/20_host.png"
echo "== bridge log"
adb logcat -d -s ChessisOnline:V '*:S' | tail -60
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis|Exception" | head -20
echo "== screen texts"
cat "$OUT/20_host.xml.txt"
