#!/bin/bash
# final158: the online play screen drawn to chess.com's measured spec, on a fixed game, and the
# evaluation toggle in its strip.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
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
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es preview 1 --es color white > "$OUT/launch.log" 2>&1
cat "$OUT/launch.log"
sleep 10
pair "$OUT/50_play"
cat "$OUT/50_play.xml.txt"
echo "== the eval toggle in the strip"
tapf "$OUT/50_play.xml" 'evaluation bar' && sleep 5
pair "$OUT/51_eval"
adb logcat -d -s GameEvalBar:V EngineFeed:V ChessisOnlineGame:V '*:S' | tail -30 > "$OUT/52_eval_log.txt" 2>&1
cat "$OUT/52_eval_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/53_crash.txt" 2>&1
cat "$OUT/53_crash.txt"
echo "== done"
