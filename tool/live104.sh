#!/bin/bash
# live104: why the drawer shows no Online/Live rows in the WebView build. Logcat captured.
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
adb shell dumpsys activity providers 2>/dev/null | grep -i -A3 "drawer" > "$OUT/providers.txt"
adb shell dumpsys activity activities 2>/dev/null | grep -E "mResumedActivity|topResumedActivity" > "$OUT/top.txt"
adb shell input tap 90 2262; sleep 4
shot "02_drawer1"
adb shell input keyevent KEYCODE_BACK; sleep 2
adb shell input tap 90 2262; sleep 4
shot "03_drawer2"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "ChessisDrawer|ChessisOnline|SAC |AndroidRuntime|FATAL" "$OUT/logcat.txt" | tail -120 > "$OUT/logcat_filt.txt"
echo "--- top:"; cat "$OUT/top.txt"
echo "--- providers:"; cat "$OUT/providers.txt"
echo "--- filt:"; tail -40 "$OUT/logcat_filt.txt"
echo "RUN OK"
