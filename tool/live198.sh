#!/bin/bash
set -eu
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha.txt"
grep -q '^c46ebfe20150ab3cbdea2570675f17715c1c8bbc5c0d26e11826843e887adc77 ' "$OUT/apk_sha.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 5; done
timeout 260 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log"
adb shell settings put global hide_error_dialogs 1
adb shell input keyevent 3
sleep 8
adb exec-out screencap -p > "$OUT/01_home.png"
adb shell input swipe 540 1900 540 700 300
sleep 6
adb exec-out screencap -p > "$OUT/02_app_drawer.png"
for i in 1 2 3; do
 if timeout 12 adb shell uiautomator dump /sdcard/sac-launcher.xml; then
   adb shell cat /sdcard/sac-launcher.xml > "$OUT/drawer.xml"
   if grep -q 'Sacrifice' "$OUT/drawer.xml"; then break; fi
 fi
 sleep 2
done
adb exec-out screencap -p > "$OUT/03_app_drawer_final.png"
