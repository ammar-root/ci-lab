#!/bin/bash
# final112: our probe host on the page the friend's app uses - https://www.chess.com/play/online
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.livechess.LiveChessActivity
sha256sum "$APK" > "$OUT/apk_sha256.txt"
pair() { adb exec-out screencap -p > "$1.png"; }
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
adb shell am start -n "$PKG/$HOST" --es url "https://www.chess.com/play/online" >/dev/null 2>&1
sleep 14
pair "$OUT/10_arena14"
sleep 18
pair "$OUT/11_arena32"
adb logcat -d -s LiveChess:V chromium:V '*:S' > "$OUT/60_log.txt"
grep -E "LiveChess" "$OUT/60_log.txt" | tail -12 | tee "$OUT/61_livechess.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
grep -o "source: https://[a-z.]*chess.com[^ ]*" "$OUT/60_log.txt" | sort -u | head -8 | tee "$OUT/63_chesscom_console.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -6 | tee "$OUT/70_crash.txt"
