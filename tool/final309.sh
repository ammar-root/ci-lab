# final309: the 26-theme drawer sweep, gated: wait for the app window to be focused, close the
# onboarding dialog only while it is actually there, and capture only when the drawer is open.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus; }
wait_app() { for i in $(seq 1 20); do focus | grep -q "$PKG" && return 0; sleep 1; done; return 1; }
close_dialog() {
  for k in 1 2 3; do
    dump "$OUT/d.xml"
    grep -qi "level" "$OUT/d.xml" || return 0
    c=$(python3 "$D/ui_tap.py" "$OUT/d.xml" '^Close$' 2>/dev/null)
    [ -z "$c" ] && c="941 779"
    adb shell input tap $c; sleep 2
  done
}
open_drawer() {
  for k in 1 2 3; do
    wait_app || { echo "app not focused, relaunching" >> "$OUT/taps.txt"; adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 6; }
    close_dialog
    adb shell input tap 87 2210; sleep 3
    dump "$OUT/w.xml"
    if grep -q "drawer_layout" "$OUT/w.xml"; then echo "drawer open try $k" >> "$OUT/taps.txt"; return 0; fi
    echo "drawer not open try $k" >> "$OUT/taps.txt"
  done
  return 1
}

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

SKINS="chessis light chesscom modern liquidglass liquidglassday ios wooden electric midnightfern blueglass goldbrown goldengrove olive copperdusk royalcurrent tealharbour slateember forestvault dustrose indigohour crimsonseal ivorysun oxbloodledger petrolnight violetcrown"

for s in $SKINS; do
  t0=$(date +%s)
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 1
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin "$s" >/dev/null 2>&1
  wait_app
  close_dialog
  open_drawer
  pair "$OUT/T_$s"
  echo "$s $(( $(date +%s) - t0 ))s $(grep -c drawer_layout "$OUT/T_$s.xml")" >> "$OUT/timing.txt"
  adb shell input tap 87 2210; sleep 1
done

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
echo "== timing and drawer hit per theme:"; cat "$OUT/timing.txt"
echo "== skins the app actually painted:"; grep -o "painted MainActivity with [a-z]*" "$OUT/logcat_full.txt" | sort | uniq -c
echo "== drawer pairs:"; grep -o "DRAWERPAIR.*" "$OUT/logcat_full.txt" | sort -u | head -40
