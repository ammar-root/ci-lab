#!/bin/bash
# live140: does the page appear once it is touched? blank-until-invalidate test.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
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
shot "01_first"
adb shell input swipe 540 1600 540 900 300; sleep 2
shot "02_after_scroll"
adb shell input swipe 540 900 540 1700 300; sleep 2
shot "03_back_up"
adb shell input tap 300 700; sleep 3
shot "04_after_tap"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (ua|console|loaderror)" "$OUT/logcat.txt" | head -20 > "$OUT/console.txt"
echo "== console/ua =="; cut -c1-300 "$OUT/console.txt"
grep -E "SAC (GEOM|LOBBY)" "$OUT/logcat.txt" | head -3 | cut -c1-300
echo "RUN OK"
