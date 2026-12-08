#!/bin/bash
# final259: every screen the app has, English and Arabic, one frame per drawer destination, plus the
# crash buffer at the end. Nothing is tapped twice; each frame is named after the id it came from.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
shot() { adb exec-out screencap -p > "$OUT/$1.png"; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$OUT/$1.xml"; python3 "$D/ui_texts.py" "$OUT/$1.xml" > "$OUT/$1.txt" 2>/dev/null; }
tap_id() { local id=$1 tag=$2; local b; b=$(grep -o "resource-id=\"$PKG:id/$id\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/$tag.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/'); if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); return 0; fi; return 1; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 25
for step in 1 2 3 4 5 6 7 8; do
  shot "00_onboard_$step"
  grep -qiE '^(Close|CONTINUE|Beginner)$' "$OUT/00_onboard_$step.txt" || true
  B=$(grep -iE '^(Close|CONTINUE|Beginner)$' "$OUT/00_onboard_$step.txt" | head -1 | grep -o '\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]' | sed 's/\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]/\1 \2 \3 \4/')
  if [ -n "$B" ]; then set -- $B; adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); sleep 6; else adb shell input keyevent 66; sleep 5; fi
done
walk() {
  local tag=$1
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
  shot "${tag}_home"
  tap_id btnOpenLeftMenu "${tag}_home" || { adb shell input keyevent 4; sleep 2; tap_id btnOpenLeftMenu "${tag}_home"; }
  sleep 3; shot "${tag}_drawer"
  local ids; ids=$(grep -o "resource-id=\"$PKG:id/nav_[A-Za-z_]*\"" "$OUT/${tag}_drawer.xml" | sed 's/.*id\///;s/"//' | sort -u)
  echo "$ids" > "$OUT/${tag}_nav_ids.txt"
  local id
  for id in $ids; do
    tap_id "$id" "${tag}_drawer" || { adb shell input keyevent 4; sleep 2; tap_id btnOpenLeftMenu "${tag}_home" && sleep 2 && tap_id "$id" "${tag}_drawer"; }
    sleep 5; shot "${tag}_${id}"
    adb shell am force-stop "$PKG"; sleep 2
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 14
    tap_id btnOpenLeftMenu "${tag}_home" && sleep 3
    shot "${tag}_drawer_again"
    cp "$OUT/${tag}_drawer_again.xml" "$OUT/${tag}_drawer.xml" 2>/dev/null
  done
}
walk en
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
walk ar
adb logcat -b crash -d > "$OUT/crash.txt" 2>&1
adb logcat -d | grep -E "FATAL|AndroidRuntime" | tail -30 > "$OUT/fatal.txt" 2>&1
echo "screens: $(ls "$OUT"/*_nav_*.png 2>/dev/null | wc -l)"
