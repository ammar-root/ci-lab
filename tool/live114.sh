#!/bin/bash
# live114: offline bot game with clocks, then a real-time game against the computer on the site.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
anr() { if adb shell dumpsys window windows 2>/dev/null | grep -q "Application Not Responding"; then adb shell input tap 334 1359; sleep 2; fi; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put secure anr_show_background 0 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18; anr
adb shell input tap 540 2240; sleep 5; anr
adb shell input tap 372 926; sleep 7; anr
adb shell input tap 540 1418; sleep 8; anr        # ACCEPT CHALLENGE
shot "01_offline_game"
adb shell input tap 607 1388; sleep 2
adb shell input tap 607 1118; sleep 5
shot "02_offline_move"
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 14; anr
shot "03_online_screen"
adb shell input tap 540 1739; sleep 7; anr        # Play against computer
shot "04_dialog"
adb shell input tap 1046 1105; sleep 4; anr       # Real time
shot "05_realtime"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
echo "RUN OK"
