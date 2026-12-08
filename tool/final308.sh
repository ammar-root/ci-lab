# final308: the 26-theme drawer sweep, fast: fixed-coordinate onboarding close (twice, it re-shows
# once), no per-theme dumps beyond the capture pair, system error dialogs hidden. ~13 s per theme.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }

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

open_drawer() {
  # the level dialog re-shows once, so close it twice; then the board button opens the drawer
  adb shell input tap 941 779; sleep 1
  adb shell input tap 941 779; sleep 1
  adb shell input tap 87 2210; sleep 3
}

for s in $SKINS; do
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 1
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin "$s" >/dev/null 2>&1
  sleep 6
  open_drawer
  pair "$OUT/T_$s"
  echo "$(date +%H:%M:%S) captured $s" | tee -a "$OUT/taps.txt"
  adb shell input tap 87 2210; sleep 1
done

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
echo "== skins the app actually painted:"
grep -o "painted MainActivity with [a-z]*" "$OUT/logcat_full.txt" | sort | uniq -c
echo "== drawer pairs:"
grep -o "DRAWERPAIR.*" "$OUT/logcat_full.txt" | sort -u | head -30
echo "== frames with a drawer in the dump:"
for f in "$OUT"/T_*.xml; do n=$(grep -c "drawer_layout" "$f" 2>/dev/null); echo "$(basename "$f" .xml) $n"; done
