#!/bin/bash
# live102: who owns the touch on the inert sheet, and does a long press land?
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
adb shell input tap 540 2240; sleep 4
adb shell input tap 372 926; sleep 6
echo "--- focus and resumed activity with the sheet up:"
adb shell dumpsys window 2>/dev/null | grep -a -E "mCurrentFocus|mFocusedApp|mInputMethodTarget" | head -5
adb shell dumpsys activity activities 2>/dev/null | grep -a -E "ResumedActivity|topResumedActivity|mResumedActivity" | head -5
echo "--- app windows in z-order:"
adb shell dumpsys window windows 2>/dev/null | grep -a -E "Window #|mOwnerUid|isVisible|mFrame=" | grep -a -A0 -B0 "chessis" | head -10
adb shell dumpsys window windows 2>/dev/null | grep -a "Window #" | head -14
echo "--- long press on Close (900ms):"
adb shell input swipe 949 812 949 812 900; sleep 3; shot "lp_close"
echo "--- tap at the very centre of ACCEPT (539,1481) again:"
adb shell input tap 539 1481; sleep 3; shot "tap_accept2"
echo "--- touch events reaching the app? window dump after:"
adb shell dumpsys window 2>/dev/null | grep -a "mCurrentFocus" | head -3
echo "--- app pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "--- app log tail:"; adb logcat -d -v brief 2>/dev/null | grep -a -iE "chessis|flutter|input" | tail -12
echo "RUN OK"
