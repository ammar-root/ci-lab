#!/bin/bash
# final37: preview48 on the device. The online game screen (night accent, bar icons from the app's own
# resources, decoration slots on the user's own row only), then the app's own Pro screen, reached
# through the drawer after closing whatever dialog is up.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

# 1. our online game screen
kill_launcher
adb shell am start -n "$PKG/$GAME" --es preview 1 --es color dark >/dev/null 2>&1; sleep 9
dump "$OUT/20_game.xml"; shot "$OUT/20_game.png"
adb shell "logcat -d | grep -iE 'bar icon|accent from the skin|premove'" > "$OUT/log_screen.txt" 2>&1

# 2. the app's own Pro screen, through the drawer
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 14
dump "$OUT/30_home.xml"
tapf "$OUT/30_home.xml" '^(Close|إغلاق)$' >/dev/null 2>&1
tapf "$OUT/30_home.xml" '^×$' >/dev/null 2>&1
adb shell input keyevent 4; sleep 2
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/31_drawer.xml"; shot "$OUT/31_drawer.png"
tapf "$OUT/31_drawer.xml" '(Pro|Chessis Pro|برو)' && { sleep 6; dump "$OUT/32_pro.xml"; shot "$OUT/32_pro.png"; }
grep -iE "member|already|activated|subscri|purchase|restore" "$OUT/32_pro.txt" > "$OUT/pro_screen.txt" 2>/dev/null
echo "== pro screen"; cat "$OUT/pro_screen.txt"
echo "== drawer rows"; head -30 "$OUT/31_drawer.txt"
