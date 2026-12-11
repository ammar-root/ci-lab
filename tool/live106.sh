#!/bin/bash
# live106: the site's own horse, untouched (diagnostic build). Probe hunts for it.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 16
adb shell input tap 940 781; sleep 3     # close the level sheet
adb shell input tap 539 360; sleep 10    # Lobby tab in the web page
shot "01_lobby_10s"
sleep 5
shot "02_lobby_15s"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep "SAC " "$OUT/logcat.txt" > "$OUT/sac.txt" 2>/dev/null
echo "--- sac lines:"; wc -l < "$OUT/sac.txt"; cut -c1-300 "$OUT/sac.txt" | tail -4
echo "RUN OK"
