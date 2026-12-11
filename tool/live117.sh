#!/bin/bash
# live117: home frame, online activity focus probes, then real-time game against the computer.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
foc() { adb shell dumpsys window 2>/dev/null | grep -m1 "mCurrentFocus" >> "$OUT/focus.txt"; }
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
sleep 20; anr
shot "00_home"; echo "home:" >> "$OUT/focus.txt"; foc
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 3;  shot "01_am3";  echo "am3:"  >> "$OUT/focus.txt"; foc
sleep 11; shot "02_am14"; echo "am14:" >> "$OUT/focus.txt"; foc
adb shell input tap 540 1739; sleep 7; anr
shot "03_dialog"; echo "dialog:" >> "$OUT/focus.txt"; foc
adb shell input tap 515 1105; sleep 5; anr
shot "04_realtime"
adb shell input tap 195 1277; sleep 3; anr
shot "05_tc"
adb shell input tap 540 1924; sleep 15; anr
shot "06_game"
sleep 9
shot "07_game_tick"
echo "end:" >> "$OUT/focus.txt"; foc
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
echo "RUN OK"
