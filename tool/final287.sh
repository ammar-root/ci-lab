#!/bin/bash
# final287: the Live move-source strip and the engine answering. Opens Live in English and in
# Arabic, presses the board's own Analyse button, photographs the result, then works the strip:
# scrolls it, picks a bot, picks Maia, comes back to the engine, and pulls the app's own engine log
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

{
  echo "== emulator ABI"
  adb shell getprop ro.product.cpu.abi
  adb shell getprop ro.product.cpu.abilist
  adb shell getprop ro.build.version.sdk
} > "$OUT/abis.txt" 2>&1
cat "$OUT/abis.txt"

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
  # the board card's own Analyse button carries the play glyph, so it is the only node that starts with it
  tapf "$OUT/30_live_$L.xml" '^▶' && { sleep 25; pair "$OUT/31_analyse_$L"; }
  # scroll down to the source strip
  adb shell input swipe 540 1700 540 900 350; sleep 3
  pair "$OUT/32_source_$L"
  tapf "$OUT/32_source_$L.xml" 'Kanya' && { sleep 14; pair "$OUT/33_bot_$L"; }
  # the strip scrolls sideways; the far end holds Maia. Swipe along the chip row itself, whose
  # height is read from the dump, so the gesture lands on the scrolling row and not on the note.
  ROW=$(python3 "$D/ui_tap.py" "$OUT/33_bot_$L.xml" 'Kanya' 2>/dev/null | awk '{print $2}')
  [ -n "$ROW" ] || ROW=1100
  echo "strip row y=$ROW" | tee -a "$OUT/taps.txt"
  for k in 1 2 3 4 5 6; do adb shell input swipe 950 $ROW 130 $ROW 350; sleep 2; done
  sleep 2
  pair "$OUT/34_strip_end_$L"
  tapf "$OUT/34_strip_end_$L.xml" 'Maia' && { sleep 14; pair "$OUT/35_maia_$L"; }
  for k in 1 2 3 4 5 6; do adb shell input swipe 130 $ROW 950 $ROW 350; sleep 2; done
  sleep 2
  pair "$OUT/36_strip_start_$L"
  tapf "$OUT/36_strip_start_$L.xml" '^(Engine|المحرك)$' && { sleep 14; pair "$OUT/37_engine_$L"; }
done

echo "== engine log file, internal"
adb shell cat "/data/data/$PKG/files/engine_log.txt" > "$OUT/engine_log.txt" 2>&1
cat "$OUT/engine_log.txt"
echo "== engine log file, external"
adb shell cat "/sdcard/Android/data/$PKG/files/engine_log.txt" > "$OUT/engine_log_ext.txt" 2>&1
cat "$OUT/engine_log_ext.txt"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "EngineFeed|ChessisLiveVision|lc0|maia|MAIA_" "$OUT/logcat_full.txt" | tail -160 > "$OUT/logcat_engine.txt"
echo "== engine logcat"
cat "$OUT/logcat_engine.txt"
