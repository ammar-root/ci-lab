#!/bin/bash
# final284: the Live move-source strip. Opens Live in English and in Arabic, photographs the strip,
# taps a bot chip, Maia and the engine, swipes the strip sideways, and pulls the engine's own log
# file off the device. Nothing here decides whether the moves are right; it shows what is on screen.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"

dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }
clear_sheet() {
  local i
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    grep -q '^Settings' "$OUT/10_first.xml.txt" && { echo "onboard ok"; return 0; }
    grep -q 'Updating to' "$OUT/10_first.xml.txt" && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Close' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'CONTINUE' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Beginner' && { sleep 6; continue; }
    sleep 5
  done
}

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

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 25
clear_sheet

open_live() {
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es vision 1 --es lang "$1" >/dev/null 2>&1
  sleep 14
}

for L in en ar; do
  open_live "$L"
  pair "$OUT/30_live_$L"
  adb shell input swipe 540 1700 540 800 350; sleep 3
  pair "$OUT/31_source_$L"
  # the strip: swipe sideways inside it so the far chips (Maia) come into view
  adb shell input swipe 900 1300 200 1300 350; sleep 3
  pair "$OUT/32_strip_scrolled_$L"
  tapf "$OUT/32_strip_scrolled_$L.xml" 'Maia' && { sleep 6; pair "$OUT/33_maia_$L"; }
  tapf "$OUT/33_maia_$L.xml" 'Engine' && { sleep 6; pair "$OUT/34_engine_$L"; }
done

echo "== engine log file, internal"
adb shell cat "/data/data/$PKG/files/engine_log.txt" > "$OUT/engine_log.txt" 2>&1
cat "$OUT/engine_log.txt"
echo "== engine log file, external"
adb shell cat "/sdcard/Android/data/$PKG/files/engine_log.txt" > "$OUT/engine_log_ext.txt" 2>&1
cat "$OUT/engine_log_ext.txt"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -iE "sacrifice|engine|stockfish|sf19|lc0|maia|exec format|cannot execute|linker|dlopen|avc: denied" "$OUT/logcat_full.txt" | tail -160 > "$OUT/logcat_engine.txt"
echo "== engine logcat"
cat "$OUT/logcat_engine.txt"
