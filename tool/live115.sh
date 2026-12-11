#!/bin/bash
# live115: Online screen + a real-time game against the computer on the site (clocks visible).
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
anr() { if adb shell dumpsys window windows 2>/dev/null | grep -q "Application Not Responding"; then adb shell input tap 334 1359; sleep 2; fi; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18; anr
adb shell input tap 540 2240; sleep 5; anr     # CONTINUE (board style)
adb shell input tap 90 2214; sleep 4; anr      # drawer
adb shell input tap 496 1882; sleep 16; anr    # Online / Play online
shot "01_online_screen"
adb shell input tap 540 1739; sleep 7; anr     # Play against computer row
shot "02_dialog"
adb shell input tap 515 1105; sleep 5; anr     # Real time tab
shot "03_realtime"
adb shell input tap 300 1352; sleep 3; anr     # first time control guess
shot "04_timecontrol"
adb shell input tap 540 1924; sleep 14; anr    # green Play against computer
shot "05_site_game"
sleep 9
shot "06_site_game_tick"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
echo "RUN OK"
