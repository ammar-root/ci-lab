#!/bin/bash
# final110: the friend's original app, driven by coordinates into its chess.com source, to answer
# whether the Cloudflare wall is the bench or our host.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=com.stealth.chessassistant
HOST=$PKG.MainActivity
ORIG=$(find priv -name "ChessHelper.apk" | head -1)
D="$(dirname "$0")"
[ -n "$ORIG" ] || { echo "original apk not in the private clone"; exit 1; }
sha256sum "$ORIG" > "$OUT/apk_sha256.txt"
pair() { adb exec-out screencap -p > "$1.png"; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell wm size | tee "$OUT/00_size.txt"
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$ORIG" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$HOST" >/dev/null 2>&1
sleep 10
pair "$OUT/10_home"
# its UI is one WebView: the cards are HTML, so they are tapped by device coordinates
adb shell input tap 818 1772        # the Analysis card ("لوحة التحليل / Analysis")
sleep 8
pair "$OUT/30_after_analysis"
sleep 14
pair "$OUT/31_analysis_late"
adb shell input tap 793 1615        # the Chess.com card, if the analysis card did nothing
sleep 8
pair "$OUT/40_after_chesscom"
sleep 16
pair "$OUT/41_chesscom_late"
adb logcat -d -s chromium:V '*:S' > "$OUT/60_log.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
grep -o "source: https://[a-z.]*chess.com[^ ]*" "$OUT/60_log.txt" | sort -u | head -8 | tee "$OUT/63_chesscom_console.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessassistant" | head -8 | tee "$OUT/70_crash.txt"
