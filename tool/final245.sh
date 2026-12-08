#!/bin/bash
# final245: the Live screen (LIVE VISION) photographed in English and Arabic, plus a hint mode
# switched on the board, and the log that says whether the engine answered.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
clear_sheet() {
  local i
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    grep -q '^Settings' "$OUT/10_first.xml.txt" && { echo "onboard: home reached on pass $i"; return 0; }
    grep -q 'Updating to' "$OUT/10_first.xml.txt" && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Close' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'CONTINUE' && { sleep 6; continue; }
    tapf "$OUT/10_first.xml" 'Beginner' && { sleep 6; continue; }
    sleep 5
  done
}
vision() { adb shell am force-stop "$PKG"; sleep 2; adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 8; adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es vision 1 "$@" >/dev/null 2>&1; sleep 14; }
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
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 25
clear_sheet

adb logcat -c
vision --es lang en
pair "$OUT/230_vision_en"
adb shell input swipe 360 1300 360 520 400; sleep 2
adb shell input swipe 360 1300 360 520 400; sleep 2
pair "$OUT/231_vision_en_mid"
adb shell input swipe 360 1300 360 400 400; sleep 2
adb shell input swipe 360 1300 360 400 400; sleep 2
pair "$OUT/232_vision_en_bottom"

vision --es lang ar
pair "$OUT/233_vision_ar"
adb shell input swipe 360 1300 360 520 400; sleep 2
adb shell input swipe 360 1300 360 520 400; sleep 2
pair "$OUT/234_vision_ar_mid"
adb shell input swipe 360 1300 360 400 400; sleep 2
adb shell input swipe 360 1300 360 400 400; sleep 2
pair "$OUT/235_vision_ar_bottom"

# back to the board and switch the hint mode to squares, so the six modes are visibly real
adb shell input swipe 360 400 360 1400 300; sleep 1
adb shell input swipe 360 400 360 1400 300; sleep 1
adb shell input swipe 360 400 360 1400 300; sleep 1
adb shell input swipe 360 400 360 1400 300; sleep 1
pair "$OUT/236_vision_ar_top"
tapf "$OUT/236_vision_ar_top.xml" 'مربعات' && sleep 4 && pair "$OUT/237_vision_squares"

adb logcat -d | grep -E "ChessisLiveVision|ChessisLive|FATAL" | tail -40 > "$OUT/238_log.txt"
python3 - "$OUT/233_vision_ar.xml.txt" <<'PY'
import re,sys
t=open(sys.argv[1],encoding='utf-8',errors='replace').read()
print('arabic lines:', len([l for l in t.splitlines() if re.search(r'[\u0600-\u06FF]',l)]))
PY
