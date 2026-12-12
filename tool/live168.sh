#!/bin/bash
# live168: the lobby's casual/rated toggle, and the draw offer row on the app's board screen.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
tap_text() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > "$OUT/ui_$1.xml" 2>&1
  b=$(grep -o "text=\"[^\"]*$1[^\"]*\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/ui_$1.xml" | head -1 | grep -o "\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]")
  [ -z "$b" ] && { echo "no node for $1"; return 1; }
  x1=$(echo "$b" | sed -E 's/^\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]$/\1/')
  y1=$(echo "$b" | sed -E 's/^\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]$/\2/')
  x2=$(echo "$b" | sed -E 's/^\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]$/\3/')
  y2=$(echo "$b" | sed -E 's/^\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]$/\4/')
  cx=$(( (x1 + x2) / 2 )); cy=$(( (y1 + y2) / 2 ))
  echo "tap $1 at $cx,$cy"
  adb shell input tap "$cx" "$cy"
}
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
adb shell am start -n "$PKG/$LOBBY" > "$OUT/am1.log" 2>&1
sleep 14
shot "l1_lobby"
tap_text casual || true
sleep 4
shot "l2_toggled"
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/$GAME" --es preview appboard > "$OUT/am2.log" 2>&1
sleep 14
adb shell input tap 1003 186; sleep 5
adb shell input tap 811 1395; sleep 5
shot "g1_draw_row"
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -E "SAC appboard|FATAL" "$OUT/logcat.txt" | tail -10 > "$OUT/logcat_tail.txt"
