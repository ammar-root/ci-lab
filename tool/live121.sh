#!/bin/bash
# live121: probe v2 (board paint chain) + dump the app's own prefs file.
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
adb shell input tap 540 2238; sleep 6; anr        # CONTINUE
adb shell input tap 398 2008; sleep 3; anr        # tournament board tile
adb shell input tap 540 2238; sleep 6; anr        # CONTINUE again if the sheet stayed
adb shell ls /data/data/$PKG/shared_prefs/ > "$OUT/prefs_list.txt" 2>&1
adb shell cat /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml > "$OUT/prefs.xml" 2>&1
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 15; anr
adb shell input tap 540 1739; sleep 8; anr        # Play against computer
adb shell input tap 515 1105; sleep 5; anr        # Real time
adb shell input tap 540 2025; sleep 15; anr       # Play 5+3
shot "01_game"
sleep 8
shot "02_game_tick"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep "SAC PROBE" "$OUT/logcat.txt" | tail -14 > "$OUT/sac.txt"
echo "--- probe lines: $(wc -l < "$OUT/sac.txt")"
cat "$OUT/sac.txt" | cut -c1-900
echo "--- prefs:"; head -40 "$OUT/prefs.xml"
echo "RUN OK"
