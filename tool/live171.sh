#!/bin/bash
# live171: the same game screen on a 360x640 phone, the shortest screen the app must fit.
# The display is resized with wm size/density instead of a new AVD, so the workflow stays as it is.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
# 360x640 at density 160: one pixel is one dp, the short-screen case
adb shell wm size 360x640 > "$OUT/wmsize.log" 2>&1
adb shell wm density 160 >> "$OUT/wmsize.log" 2>&1
adb shell wm size >> "$OUT/wmsize.log" 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell am start -n "$PKG/$GAME" --es preview appboard --es color dark > "$OUT/am1.log" 2>&1
sleep 14
shot "d1_black"
adb shell wm size reset >/dev/null 2>&1
adb shell wm density reset >/dev/null 2>&1
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -E "SAC appboard|FATAL" "$OUT/logcat.txt" | tail -10 > "$OUT/logcat_tail.txt"
