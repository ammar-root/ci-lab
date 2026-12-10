#!/bin/bash
# board83: the bubble face centred, and the card open. Shoots the closed bubble, then taps it.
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
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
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
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" >/dev/null 2>&1
sleep 4
shot "live_screen_a"
sleep 5
shot "live_screen_b"
adb shell input tap 540 1144
sleep 3
adb shell input tap 540 1648
sleep 9
adb shell input tap 854 1582
sleep 12
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 10
settle
# The app's board-style sheet is a fresh-install step, so it is answered here and not in the app.
# uiautomator dumps go stale on this screen, so the button is looked for in the pixels instead: the
# raw screencap is RGBA after a 12-byte header, and the sheet's CONTINUE is a saturated blue.
continue_visible() {
  adb exec-out screencap > "$OUT/raw.bin" 2>/dev/null || return 1
  local px
  px=$(dd if="$OUT/raw.bin" bs=1 skip=9657372 count=4 2>/dev/null | od -An -tu1)
  set -- $px
  [ $# -ge 3 ] || return 1
  [ "$3" -gt 140 ] && [ $(( $3 - $1 )) -gt 50 ]
}
answered=0
for i in $(seq 1 20); do
  if continue_visible; then
    echo "sheet CONTINUE seen on attempt $i"
    adb shell input tap 540 2235
    sleep 4
    if continue_visible; then echo "sheet still up after tap"; else echo "sheet gone"; answered=1; break; fi
  else
    sleep 3
  fi
done
echo "sheet answered=$answered"
settle
shot "live_clean_a"
settle
# The engine must have returned before the picture is worth taking: the frame has to carry the eval,
# the best line and the arrow together, not a card that still says Thinking.
sleep 35
settle
shot "bubble_closed_a"
sleep 8
shot "bubble_closed_b"

# the bubble sits at the top right; tapping it opens the card
adb shell input tap 992 190
sleep 4
shot "card_open_a"
sleep 5
shot "card_open_b"
adb shell input tap 992 190
sleep 3
shot "bubble_again"

echo "--- panel lines:"; adb logcat -d 2>/dev/null | grep -aiE "ChessisLive: read|ChessisLive: answered|ChessisOnnx|window scan|OverlayPanel|panel mode|ChessisBoardScanner" | tail -12
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -6
echo "RUN OK"
