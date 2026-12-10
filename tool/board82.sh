#!/bin/bash
# board82: does Live's own scanner read Chessis's board? Start Live over the app's bot game and
# report what the scanner says about the frame in front of it.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
texts() { uidump "$1"; python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:70],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1

settle() {
  for i in $(seq 1 10); do
    uidump "s$i"
    if grep -q "Pick your board style" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 540 2237; sleep 4; continue
    fi
    if grep -q "New to chess" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 372 926; sleep 5; continue
    fi
    if grep -q "ACCEPT CHALLENGE\|Kanya wants" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 943 807; sleep 3; continue
    fi
    return 0
  done
}

adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 12
settle
sleep 3
shot "board_app"
texts board_app | head -20

# Live, declared as a bot game, then back to the board with the panel floating over it
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" > "$OUT/launch_live.txt" 2>&1
sleep 8
shot "live0"
adb shell input tap 540 1144
sleep 3
shot "declared"
adb shell input tap 540 1648
sleep 9
shot "consent"
adb shell input tap 854 1582
sleep 12
shot "panel_over_live"

# bring the app's own board back in front; the overlay stays on top of it
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 10
# the board-style sheet comes back with the board; answer it before judging the frame
settle
sleep 4
shot "panel_over_board_a"
sleep 8
shot "panel_over_board_b"

echo "--- scanner lines:"; adb logcat -d 2>/dev/null | grep -aiE "ChessisBoardScanner|chessis-scanner|piece templates|boardScore|recognis" | tail -25
echo "--- live lines:"; adb logcat -d 2>/dev/null | grep -aiE "chessislive|OverlayService|LiveSession|LiveWiring" | tail -25
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -8
echo "RUN OK"
