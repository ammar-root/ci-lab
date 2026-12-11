#!/bin/bash
# live124: pull the app database before and after picking a board style.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
pull() { adb exec-out cat /data/data/$PKG/databases/myappdb.db > "$OUT/db_$1.db" 2>/dev/null; adb exec-out cat /data/data/$PKG/databases/myappdb.db-wal > "$OUT/db_$1.wal" 2>/dev/null; ls -la "$OUT/db_$1.db" | awk '{print $5, $9}'; }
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
sleep 22; anr
shot "01_sheet"
pull 0
adb shell input tap 398 2008; sleep 5; anr
shot "02_picked"
pull 1
adb shell input tap 540 2238; sleep 9; anr
shot "03_home"
pull 2
echo "RUN OK"
