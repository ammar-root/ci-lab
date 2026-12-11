#!/bin/bash
# live107: full first-run sequence, then drawer, then the lobby home (site's own horse).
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
adb shell input tap 540 2240; sleep 5      # board style CONTINUE
shot "02_after_board"
adb shell input tap 372 926; sleep 7       # level: New to chess
shot "03_after_level"
adb shell input keyevent KEYCODE_BACK; sleep 3
shot "04_after_back"
adb shell input tap 90 2214; sleep 4       # hamburger -> drawer
shot "05_drawer"
adb shell uiautomator dump /sdcard/w.xml >/dev/null 2>&1; adb pull /sdcard/w.xml "$OUT/w.xml" >/dev/null 2>&1
adb shell input keyevent KEYCODE_BACK; sleep 2
adb shell input tap 539 360; sleep 12      # Lobby tab in the web page
shot "06_lobby"
sleep 6
shot "07_lobby_late"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep "SAC " "$OUT/logcat.txt" > "$OUT/sac.txt" 2>/dev/null
echo "--- sac bytes:"; wc -c < "$OUT/sac.txt"
echo "--- drawer xml rows:"; grep -oE 'text="[^"]{1,40}"' "$OUT/w.xml" 2>/dev/null | head -20
echo "RUN OK"
