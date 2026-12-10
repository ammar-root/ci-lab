#!/bin/bash
# live93: the page edits - branding lines hidden, brain mark in place of the horse.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 14
shot "01_home_edited"
adb shell input swipe 540 1500 540 900 400; sleep 3
shot "02_home_scrolled_edited"
echo "--- open a tournament row"
adb shell input tap 376 1600; sleep 8
shot "03_tournament_page"
echo "--- back"
adb shell input keyevent 4; sleep 4
shot "04_back_home"
echo "--- injection log:"; adb logcat -d 2>/dev/null | grep -a 'SAC ' | tail -12
echo "--- webview errors:"; adb logcat -d 2>/dev/null | grep -aiE 'net::ERR|ERR_NAME|ERR_CONNECTION' | tail -4
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -4
echo "RUN OK"
