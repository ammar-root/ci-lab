#!/bin/bash
# final295: the read matrix. Renders every theme, piece set, position, side, orientation,
# placement and scale into frames and reads them with the same recogniser Live uses.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

# the app's own board colours, when the bench has them; otherwise the matrix uses the default pair
adb shell mkdir -p /sdcard/Android/data/$PKG/files >/dev/null 2>&1
if [ -f "$D/readmatrix-themes.txt" ]; then
  adb push "$D/readmatrix-themes.txt" /sdcard/Android/data/$PKG/files/readmatrix-themes.txt >/dev/null 2>&1
fi

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.LiveVisionActivity" \
  --es matrix 1 --es sets "cburnett,chessis,alpha,maestro,letter" >/dev/null 2>&1
sleep 120
adb shell screencap -p > "$OUT/70_matrix_screen.png"
adb shell run-as "$PKG" ls /sdcard/Android/data/$PKG/files >/dev/null 2>&1
adb pull /sdcard/Android/data/$PKG/files/readmatrix.csv "$OUT/readmatrix.csv" >/dev/null 2>&1
adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep "ReadMatrix" "$OUT/logcat_full.txt" | tail -40 > "$OUT/matrix_log.txt"
tail -5 "$OUT/matrix_log.txt"
echo "rows in csv: $(wc -l < "$OUT/readmatrix.csv" 2>/dev/null || echo 0)"
