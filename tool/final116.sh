#!/bin/bash
# final116: the board-colour picker, reachable from the lobby, and a Lichess blue board after picking it.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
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
adb shell am start -n "$PKG/$LOBBY" --ez host true --ez nogame true >/dev/null 2>&1
sleep 9
pair "$OUT/10_lobby"
tapf "$OUT/10_lobby.xml" "Board colour" || echo "board colour card not found"
sleep 4
pair "$OUT/20_theme"
tapf "$OUT/20_theme.xml" "Blue" || echo "blue not in the list"
sleep 4
pair "$OUT/30_picked"
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$GAME" --ez host true --ez nogame true >/dev/null 2>&1
sleep 14
pair "$OUT/40_board"
adb logcat -d -s BoardPalette:V '*:S' | tail -6 | tee "$OUT/50_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 | tee "$OUT/70_crash.txt"
