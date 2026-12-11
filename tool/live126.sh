#!/bin/bash
# live126: settings screens, then measure the app's own board colours per theme name.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
PREFS=/data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml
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
adb shell input tap 398 2008; sleep 4; anr          # tournament tile -> writes pr_board_color
adb shell input tap 540 2238; sleep 9; anr          # CONTINUE
shot "02_home_green"
adb shell input tap 90 2214; sleep 5; anr           # drawer
shot "03_drawer"
adb shell input tap 599 1738; sleep 9; anr          # Settings
shot "04_settings"
adb shell input swipe 540 1700 540 900 300; sleep 3; anr; shot "05_settings_s1"
adb shell input swipe 540 1700 540 900 300; sleep 3; anr; shot "06_settings_s2"
adb shell input swipe 540 1700 540 900 300; sleep 3; anr; shot "07_settings_s3"
for n in brown green blue purple grey wood canvas marble metal maple oak chessis; do
  adb shell am force-stop "$PKG"; sleep 2
  adb shell "sed -i 's|<string name=\"pr_board_color\">[^<]*</string>|<string name=\"pr_board_color\">$n</string>|' $PREFS"
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 11; anr
  shot "c_$n"
  adb shell "grep -o 'pr_board_color\">[^<]*' $PREFS" >> "$OUT/colors_applied.txt" 2>&1
done
echo "--- applied:"; cat "$OUT/colors_applied.txt"
echo "RUN OK"
