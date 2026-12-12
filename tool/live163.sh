#!/bin/bash
# live163: the Live panel and Live settings in Arabic (v298, LiveStrings AR map).
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell getprop persist.sys.locale >> "$OUT/locale.log" 2>&1
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" > "$OUT/launch_live.txt" 2>&1
sleep 12
shot "a1_live_ar"
adb shell am start -n "$PKG/com.chessis.live.android.LiveSettingsActivity" > "$OUT/launch_settings.txt" 2>&1
sleep 10
shot "a2_live_settings_ar"
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -iE "LiveWiring|FATAL|AndroidRuntime" "$OUT/logcat.txt" | tail -20 > "$OUT/logcat_tail.txt"
