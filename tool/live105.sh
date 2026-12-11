#!/bin/bash
# live105: dismiss the level sheet, open the drawer, capture it. Then the lobby footer.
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
shot "01_launch"
adb shell input tap 940 781; sleep 3     # close the level sheet
shot "02_sheet_closed"
adb shell input tap 90 2214; sleep 4     # hamburger
shot "03_drawer"
adb shell input keyevent KEYCODE_BACK; sleep 2
adb shell input tap 539 360; sleep 6     # Lobby tab in the web page
shot "04_lobby"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "ChessisDrawer|SAC " "$OUT/logcat.txt" | grep -v "header mark applied" | tail -40 > "$OUT/filt.txt"
echo "--- drawer log:"; cat "$OUT/filt.txt"
echo "RUN OK"
