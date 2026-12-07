#!/bin/bash
# final126: the launcher icon and name, on the home screen and in the app drawer.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
echo "install ok"
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
adb shell input keyevent 3 >/dev/null 2>&1
sleep 5
pair "$OUT/10_home"
adb shell input swipe 540 2100 540 500 250 >/dev/null 2>&1
sleep 4
pair "$OUT/20_drawer"
adb shell input swipe 540 2100 540 700 250 >/dev/null 2>&1
sleep 3
pair "$OUT/30_drawer2"
grep -i "sacrifice\|bobo\|chessis" "$OUT/20_drawer.xml.txt" "$OUT/30_drawer2.xml.txt" 2>/dev/null | head -5
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 | tee "$OUT/70_crash.txt"
