#!/bin/bash
# live91: the Online screen as a WebView on the real site. Proves what loads, signed out.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1
  python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r' text="([^"]+)"',x):
    print(m.group(1)[:80])
PY
  head -30 "$OUT/$1_texts.txt"
}
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
echo "--- ping lichess from the emulator:"; adb shell ping -c 2 lichess.org 2>&1 | tail -3
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 12
shot "01_web_12s"; texts "web12_t"
sleep 10
shot "02_web_22s"; texts "web22_t"
adb shell input swipe 540 1500 540 1150 400
sleep 3
shot "03_web_scrolled"; texts "web_scrolled_t"
adb shell input swipe 540 1500 540 1200 400
sleep 3
shot "04_web_scrolled2"; texts "web_scrolled2_t"
adb shell input keyevent 4
sleep 2
shot "05_after_back"
echo "--- webview errors:"; adb logcat -d 2>/dev/null | grep -aiE 'chromium|net::ERR' | tail -8
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -5
echo "RUN OK"
