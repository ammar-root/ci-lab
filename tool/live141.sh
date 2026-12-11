#!/bin/bash
# live141: prove the new image renders the site, in the system browser and in the app with no skin.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 60); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
echo "== image =="; adb shell getprop ro.build.version.sdk; adb shell getprop ro.build.version.release
adb shell dumpsys webviewupdate 2>/dev/null | grep -iE "Current WebView package|version" | head -4 | tee "$OUT/webview.txt"
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
adb uninstall "$PKG" >/dev/null 2>&1
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell input tap 540 2238; sleep 6
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 22
shot "01_app_noskin"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (ua|console|loaderror|bare)" "$OUT/logcat.txt" | head -6 | cut -c1-260 | tee "$OUT/console.txt"
# the same page in the image's own browser
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/" > /dev/null 2>&1
sleep 14; shot "02_chrome_a"
adb shell input tap 540 2100; sleep 14; shot "03_chrome_b"
adb shell input tap 540 2100; sleep 10; shot "04_chrome_c"
echo "RUN OK"
