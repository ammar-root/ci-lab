#!/bin/bash
# live139: v279 + the same page in the system browser, to separate our skin from the site.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20
adb shell input tap 540 2238; sleep 6
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 25
shot "01_app_lobby"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (DIR|WIDE|GEOM|LOBBY|applied|HIDEFOOT|console|loaderror|ua)" "$OUT/logcat.txt" | tail -30 > "$OUT/applied.txt"
cut -c1-400 "$OUT/applied.txt"
# the same page, same device, no skin: the system browser
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/" > /dev/null 2>&1
sleep 18
shot "02_chrome_lobby"
echo "RUN OK"
