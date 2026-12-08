# final305: probe - real app uid, what the onboarding surfaces are, whether Close sticks,
# whether the drawer opens, and what the app stores in its own prefs.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "NO VIEW for /$2/" | tee -a "$OUT/taps.txt"; return 1; }; echo "tap $c /$2/" | tee -a "$OUT/taps.txt"; adb shell input tap $c; }

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

echo "== package line with uid:"
adb shell pm list packages -U | grep "$PKG" | tee "$OUT/uid.txt"

adb logcat -c >/dev/null 2>&1
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin midnightfern >/dev/null 2>&1
sleep 10
pair "$OUT/P1_start"
echo "== skin painted (intent extra midnightfern):"
adb logcat -d | grep -o "painted MainActivity with [a-z]*" | sort | uniq -c | tee "$OUT/skinlog.txt"

echo "== prefs listing:"
adb shell "ls -l /data/data/$PKG/shared_prefs/" | tee "$OUT/prefs_ls.txt"
echo "== prefs contents:"
adb shell "for f in /data/data/$PKG/shared_prefs/*; do echo \"-- \$f\"; cat \$f; done" | tee "$OUT/prefs_cat.txt"

echo "== close the level dialog once:"
tapf "$OUT/P1_start.xml" '^Close$'; sleep 3
pair "$OUT/P2_after_close"
grep -c "What's your level" "$OUT/P2_after_close.xml.txt" | tee -a "$OUT/notes.txt"
echo "== close it a second time if it came back:"
tapf "$OUT/P2_after_close.xml" '^Close$'; sleep 3
pair "$OUT/P3_after_close2"
grep -c "What's your level" "$OUT/P3_after_close2.xml.txt" | tee -a "$OUT/notes.txt"

echo "== tap the board button:"
adb shell input tap 87 2210; sleep 4
pair "$OUT/P4_drawer"
echo -n "drawer_layout hits in dump: "; grep -c "drawer_layout" "$OUT/P4_drawer.xml" | tee -a "$OUT/notes.txt"
echo -n "nav_header hits in dump: "; grep -c "nav_header" "$OUT/P4_drawer.xml" | tee -a "$OUT/notes.txt"

echo "== prefs after interaction:"
adb shell "for f in /data/data/$PKG/shared_prefs/*; do echo \"-- \$f\"; cat \$f; done" | tee "$OUT/prefs_after.txt"
adb logcat -d > "$OUT/logcat_full.txt"
echo "== done"
