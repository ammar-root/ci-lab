#!/bin/bash
# live122: where the app keeps board theme and piece set, and what its settings screen offers.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
anr() { if adb shell dumpsys window windows 2>/dev/null | grep -q "Application Not Responding"; then adb shell input tap 334 1359; sleep 2; fi; }
dump_ds() { for f in $(adb shell ls /data/data/$PKG/files/datastore/ 2>/dev/null | tr -d '\r'); do adb exec-out cat "/data/data/$PKG/files/datastore/$f" > "$OUT/ds_$1_$f.bin" 2>/dev/null; done; adb shell ls -la /data/data/$PKG/files/datastore/ > "$OUT/ds_$1_list.txt" 2>&1; }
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
adb shell input tap 540 2238; sleep 7; anr         # CONTINUE, default chessis board
dump_ds a
shot "01_default_home"
adb shell input tap 90 2214; sleep 5; anr          # drawer
shot "02_drawer"
adb shell input tap 599 1738; sleep 8; anr         # Settings row (guess)
shot "03_settings"
adb shell input swipe 540 1700 540 900 300; sleep 3; anr
shot "04_settings_scroll"
adb shell input swipe 540 1700 540 900 300; sleep 3; anr
shot "05_settings_scroll2"
echo "RUN OK"
