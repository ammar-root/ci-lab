#!/bin/bash
# live132: v270 - proof that a credential page leaves the app for the real browser, and never loads in our web view.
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
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20; anr
adb shell input tap 540 2238; sleep 6; anr
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 17; anr
shot "01_online"
adb shell input tap 460 250; sleep 9; anr        # دخول  (sign in)
shot "02_after_signin_tap"
adb shell dumpsys activity activities 2>/dev/null | grep -m3 -E "topResumedActivity|ResumedActivity" > "$OUT/focus.txt"
adb shell input keyevent 4; sleep 5; anr
shot "03_back_in_app"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC credential|SAC applied" "$OUT/logcat.txt" | tail -6 > "$OUT/applied.txt"
cat "$OUT/applied.txt" | cut -c1-220
echo "--- focus"; cat "$OUT/focus.txt"
echo "RUN OK"
