#!/bin/bash
# live103: the drawer, to show the Online subtitle without the brand name.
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
echo "--- apk:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
adb shell input tap 540 2240; sleep 4      # board style CONTINUE
adb shell input tap 372 926; sleep 6       # level
adb shell input tap 949 812; sleep 5       # close the bot sheet
shot "01_after_sheets"
adb shell input tap 90 2262; sleep 4       # open menu / drawer
shot "02_drawer"
adb shell input tap 90 2262; sleep 2
adb shell input tap 540 1500; sleep 3
shot "03_board_tools"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
