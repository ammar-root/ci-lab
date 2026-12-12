#!/bin/bash
# live165: rematch from the result screen, then the game screen's three-dot sheet (to find resign).
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell am start -n "$PKG/$GAME" --es preview opera > "$OUT/am1.log" 2>&1
sleep 14
shot "r1_result"
adb shell input tap 291 921; sleep 12
shot "r2_after_rematch"
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/$GAME" --es preview appboard > "$OUT/am2.log" 2>&1
sleep 14
adb shell input tap 1003 186; sleep 5
shot "r3_sheet"
adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/r3_sheet.xml" 2>&1
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -E "SAC appboard last move|FATAL|AndroidRuntime" "$OUT/logcat.txt" | tail -20 > "$OUT/logcat_tail.txt"
