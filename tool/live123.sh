#!/bin/bash
# live123: find where the app stores board theme and piece set.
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
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20; anr
adb shell input tap 398 2008; sleep 4; anr         # tournament board tile
shot "01_pick_tournament"
adb shell input tap 540 2238; sleep 8; anr         # CONTINUE
shot "02_home_tournament"
adb shell ls -la /data/data/$PKG/databases/ > "$OUT/db_list.txt" 2>&1
adb shell ls -la /data/data/$PKG/files/ > "$OUT/files_list.txt" 2>&1
adb shell "grep -rl tournament /data/data/$PKG/ 2>/dev/null" > "$OUT/grep_tournament.txt" 2>&1
adb shell "grep -rl cburnett /data/data/$PKG/ 2>/dev/null" > "$OUT/grep_cburnett.txt" 2>&1
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml > "$OUT/chessis_online.xml" 2>&1
adb shell cat /data/data/$PKG/shared_prefs/asset_pack_confirmation.xml > "$OUT/asset_pack.xml" 2>&1
echo "--- db_list"; cat "$OUT/db_list.txt"
echo "--- files_list"; cat "$OUT/files_list.txt" | head -20
echo "--- grep tournament"; cat "$OUT/grep_tournament.txt"
echo "--- grep cburnett"; cat "$OUT/grep_cburnett.txt"
echo "--- chessis_online"; cat "$OUT/chessis_online.xml" | head -30
echo "--- asset_pack"; cat "$OUT/asset_pack.xml" | head -20
echo "RUN OK"
