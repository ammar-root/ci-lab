#!/bin/bash
# final34: preview46 on the device. The accent must be the app's own blue (#4286F5) on the opening
# title, the chip and the stopwatch, and the two decoration slots must show on the user's own row
# only, with the drawn gems as the default. The launcher is killed before every step because its ANR
# dialog covered the app in the previous run.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
sha256sum "$APK" > "$OUT/apk_sha256.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
texts() { python3 "$(dirname "$0")/ui_texts.py" "$1" > "$1.txt"; }
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
open_game() { kill_launcher; adb shell am start -n "$PKG/$GAME" --es preview 1 --es color "$1" >/dev/null 2>&1; sleep 9; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

open_game dark
kill_launcher; sleep 1
adb exec-out screencap -p > "$OUT/20_game_white.png"
dump_ui "$OUT/20_game_white.xml"; texts "$OUT/20_game_white.xml"
{
  echo "== theme blob"
  adb shell "cat /data/data/$PKG/shared_prefs/ammar_theme.xml 2>&1"
  echo "== slot prefs"
  adb shell "grep -iE 'badge|gem|emoji' /data/data/$PKG/shared_prefs/*.xml 2>&1"
  echo "== theme log"
  adb shell "logcat -d | grep -iE 'OnlineTheme|accent from the skin'" 2>&1
} > "$OUT/theme_state.txt" 2>&1

open_game light
kill_launcher; sleep 1
adb exec-out screencap -p > "$OUT/21_game_light.png"

echo "== theme state"
cat "$OUT/theme_state.txt"
echo "== done"
[ "$FAIL" = "0" ] || { echo "--- failures (not fatal) ---"; cat "$OUT/failures.txt"; }
