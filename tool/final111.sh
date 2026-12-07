#!/bin/bash
# final111: drive the friend's app to its chess.com arena. Its UI is one Cordova WebView, so the
# source card is tapped by coordinates and the page is scrolled to its start button.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=com.stealth.chessassistant; HOST=$PKG.MainActivity
ORIG=$(find priv -name "ChessHelper.apk" | head -1)
[ -n "$ORIG" ] || { echo "original apk missing"; exit 1; }
sha256sum "$ORIG" > "$OUT/apk_sha256.txt"
pair() { adb exec-out screencap -p > "$1.png"; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$ORIG" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$HOST" >/dev/null 2>&1
sleep 10
adb shell input tap 793 1615          # the Chess.com card
sleep 3
pair "$OUT/10_card"
adb shell input swipe 540 1700 540 800 300; sleep 1
adb shell input swipe 540 1700 540 800 300; sleep 2
pair "$OUT/20_scrolled"
adb shell input tap 540 2050          # where the start button sits at the bottom of the page
sleep 4
pair "$OUT/30_started"
sleep 18
pair "$OUT/31_arena"
adb logcat -d -s chromium:V '*:S' > "$OUT/60_log.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
grep -o "source: https://[a-z.]*chess.com[^ ]*" "$OUT/60_log.txt" | sort -u | head -8 | tee "$OUT/63_chesscom_console.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessassistant" | head -8 | tee "$OUT/70_crash.txt"
