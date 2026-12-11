#!/bin/bash
# live119: settings screens, non-default board style, then a site game (does the site follow app settings?)
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
anr() { if adb shell dumpsys window windows 2>/dev/null | grep -q "Application Not Responding"; then adb shell input tap 334 1359; sleep 2; fi; }
alive() { adb shell pidof "$PKG" > /dev/null 2>&1; }
relaunch() { adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 16; }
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
sleep 20; anr
adb shell input tap 398 2008; sleep 4; anr        # tournament board tile
shot "01_boardstyle"
adb shell input tap 540 2238; sleep 8; anr        # CONTINUE
shot "02_home_tournament"
adb shell input tap 90 2214; sleep 5; anr         # drawer
shot "03_drawer"
adb shell input tap 599 1738; sleep 8; anr        # Settings row
shot "04_settings"
adb shell input swipe 540 1600 540 900 300; sleep 3; anr
shot "05_settings_scroll"
adb shell input swipe 540 1600 540 900 300; sleep 3; anr
shot "06_settings_scroll2"
alive || relaunch
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 15; anr
shot "07_online"
adb shell input tap 540 1739; sleep 8; anr        # Play against computer
shot "08_dialog"
adb shell input tap 515 1105; sleep 5; anr        # Real time
shot "09_realtime"
adb shell input tap 540 2025; sleep 12; anr       # green Play (5+3)
shot "10_game"
sleep 9
shot "11_game_tick"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
echo "RUN OK"
