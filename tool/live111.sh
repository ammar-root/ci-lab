#!/bin/bash
# live111: same three frames, with the launcher ANR kept out of the way.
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
adb shell input tap 949 812; sleep 5; anr
shot "01_drawer"
adb shell input keyevent KEYCODE_BACK; sleep 2
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 15; anr
shot "02_lobby"
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 2
adb shell input swipe 540 1900 540 400 260; sleep 3; anr
shot "03_footer"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep "SAC applied" "$OUT/logcat.txt" | tail -2 > "$OUT/applied.txt"
echo "--- applied:"; cat "$OUT/applied.txt"
echo "RUN OK"
