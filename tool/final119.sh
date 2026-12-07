#!/bin/bash
# final119: pick Blue from the list with a tap, then photograph the board it paints.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
THEME=com.chessimprovement.chessis.online.ThemeActivity
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell pm disable-user --user 0 com.android.chrome >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/$THEME" >/dev/null 2>&1
sleep 8
pair "$OUT/10_theme"
# a short swipe: enough to bring Blue up, not enough to pass it
found=0
for i in 1 2 3 4; do
  if python3 "$D/ui_texts.py" "$OUT/10_theme.xml" 2>/dev/null | grep -q '^Blue '; then found=1; break; fi
  adb shell input swipe 540 1100 540 830 400; sleep 2
  pair "$OUT/10_theme"
done
if [ "$found" = "1" ] && tapf "$OUT/10_theme.xml" "Blue"; then
  echo "tapped Blue in the list"
else
  echo "Blue never landed on screen after four short swipes"
fi
sleep 4
pair "$OUT/20_after_tap"
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml > "$OUT/25_prefs.xml" 2>&1
cat "$OUT/25_prefs.xml"
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$GAME" --es preview pv1 >/dev/null 2>&1
sleep 12
pair "$OUT/30_board"
adb logcat -d -s BoardPalette:V '*:S' | tail -5 | tee "$OUT/50_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 | tee "$OUT/70_crash.txt"
