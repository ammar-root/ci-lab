#!/bin/bash
# final36: does this build already read Pro as owned? Fresh install, then the app's own Pro screen and
# a Pro-gated control, photographed. Read-only: nothing here patches anything.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }
pro_prefs() { adb shell "grep -iE 'pro|subscription' /data/data/$PKG/shared_prefs/*.xml" > "$1" 2>&1; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 18
pro_prefs "$OUT/prefs_after_launch.txt"
dump "$OUT/10_home.xml"; shot "$OUT/10_home.png"
for i in 1 2 3 4 5 6; do
  tapf "$OUT/10_home.xml" '^(CONTINUE|متابعة)$' && { sleep 4; dump "$OUT/10_home.xml"; continue; }
  tapf "$OUT/10_home.xml" '^(Intermediate|متوسط)$' && { sleep 4; dump "$OUT/10_home.xml"; continue; }
  break
done
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/20_drawer.xml"; shot "$OUT/20_drawer.png"
tapf "$OUT/20_drawer.xml" '^(Pro|Chessis Pro|برو)$' && { sleep 6; dump "$OUT/21_pro.xml"; shot "$OUT/21_pro.png"; }
grep -iE "pro member|already|activated|subscribe|purchase" "$OUT/21_pro.txt" > "$OUT/pro_screen.txt" 2>/dev/null
adb shell input keyevent 4; sleep 2
adb shell input keyevent 4; sleep 2
dump "$OUT/22_home2.xml"
tapf "$OUT/22_home2.xml" '^(Analyze|تحليل)$' && { sleep 8; dump "$OUT/30_analyze.xml"; shot "$OUT/30_analyze.png"; }
adb shell "logcat -d | grep -iE 'pro|billing|purchase|entitlement'" > "$OUT/log_pro.txt" 2>&1
echo "== prefs after launch"; cat "$OUT/prefs_after_launch.txt"
echo "== pro screen"; cat "$OUT/pro_screen.txt"
