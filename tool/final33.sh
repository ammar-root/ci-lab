#!/bin/bash
# final33: what the app reads to decide Pro, and what it gets on a fresh install of this build.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20
adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1
{
  echo "== shared_prefs files"
  adb shell "ls -l /data/data/$PKG/shared_prefs/ 2>&1"
  for f in $(adb shell "ls /data/data/$PKG/shared_prefs/ 2>/dev/null" | tr -d '\r'); do
    echo "== $f"
    adb shell "cat /data/data/$PKG/shared_prefs/$f 2>&1"
  done
  echo "== databases"
  adb shell "ls /data/data/$PKG/databases/ 2>&1"
} > "$OUT/prefs.txt" 2>&1
grep -inE "pro|premium|purchase|billing|subscri" "$OUT/prefs.txt" | head -40 > "$OUT/prefs_pro.txt"
adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
adb shell cat /sdcard/u.xml > "$OUT/10_home.xml" 2>/dev/null
python3 "$(dirname "$0")/ui_texts.py" "$OUT/10_home.xml" > "$OUT/10_home.txt" 2>/dev/null
grep -inE "pro|premium|subscri|restore" "$OUT/10_home.txt" | head -20 > "$OUT/home_pro.txt"
adb exec-out screencap -p > "$OUT/10_home.png"
adb shell "logcat -d | grep -iE 'billing|purchase|pro_|prostatus|premium'" > "$OUT/log_pro.txt" 2>&1
echo "== done"
cat "$OUT/prefs_pro.txt" "$OUT/home_pro.txt"
