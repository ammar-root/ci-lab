#!/bin/bash
# final109: the friend's original app on the same emulator against chess.com - is the Cloudflare wall
# ours or the bench's?
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=com.stealth.chessassistant
HOST=$PKG.MainActivity
ORIG=$(find priv -name "ChessHelper.apk" | head -1)
[ -n "$ORIG" ] || { echo "original apk not in the private clone"; find priv -maxdepth 2 -name "*.apk" | head -5; exit 1; }
D="$(dirname "$0")"
sha256sum "$ORIG" > "$OUT/apk_sha256.txt"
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
adb shell pm list packages | grep -iE "chrome" | tee "$OUT/01_browsers.txt"
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$ORIG" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$HOST" >/dev/null 2>&1
sleep 12
pair "$OUT/10_orig12"
cat "$OUT/10_orig12.xml.txt" | head -20 | tee "$OUT/11_orig12_texts.txt"
# go to the page source that matters, whatever the picker calls it
for pat in "Analysis" "Analyse" "analysis"; do
  tapf "$OUT/10_orig12.xml" "$pat" && break
done
sleep 8
pair "$OUT/20_aftertap"
sleep 18
pair "$OUT/21_origchesscom"
adb logcat -d -s chromium:V Capacitor:V CordovaLog:V '*:S' > "$OUT/60_log.txt"
grep -c "challenges.cloudflare.com" "$OUT/60_log.txt" | tee "$OUT/62_cloudflare_hits.txt"
grep -o "source: https://www.chess.com[^ ]*" "$OUT/60_log.txt" | sort -u | head -10 | tee "$OUT/63_chesscom_console.txt"
grep -iE "cloudflare|turnstile|verif" "$OUT/21_origchesscom.xml.txt" | head -5 | tee "$OUT/64_wall_texts.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessassistant" | head -10 | tee "$OUT/70_crash.txt"
