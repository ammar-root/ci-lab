# final312: the 26-theme drawer sweep with the capture that works - wait for the app window to be
# focused, close the onboarding dialog twice (it re-shows once), open the drawer, settle, shoot.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus; }
wait_app() { for i in $(seq 1 25); do focus | grep -q "$PKG" && return 0; sleep 1; done; return 1; }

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
  wait_app || echo "$s: app never came up" >> "$OUT/taps.txt"
  sleep 2
  adb shell input tap 941 779; sleep 1
  adb shell input tap 941 779; sleep 1
  adb shell input tap 87 2210; sleep 3
  adb exec-out screencap -p > "$OUT/T_$s.png"
  echo "$s $(( $(date +%s) - t0 ))s" >> "$OUT/timing.txt"
  adb shell input tap 87 2210; sleep 1
done

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
echo "== timing:"; cat "$OUT/timing.txt"
echo "== skins painted:"; grep -o "painted MainActivity with [a-z]*" "$OUT/logcat_full.txt" | sort | uniq -c
