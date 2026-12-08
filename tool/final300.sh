# final297: photograph the Themes screen with the four new palettes - orbit and hero, the whole
# list scrolled end to end, each new palette selected, day mode, Arabic, and a themed app screen.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
PREFS=/data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml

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

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
pair "$OUT/89_home"
tapf "$OUT/89_home.xml" '^Close$'; sleep 3

# day mode, then the drawer, then the drawer's own row colours from the log
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 9
for k in 1 2 3 4 5; do
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
  adb shell cat /sdcard/u.xml > "$OUT/f.xml"
  python3 "$D/ui_texts.py" "$OUT/f.xml" > "$OUT/f.txt" 2>/dev/null
  if grep -qi "Liquid glass .day." "$OUT/f.txt"; then
    c=$(python3 "$D/ui_tap.py" "$OUT/f.xml" 'Liquid glass .day.'); echo "tap $c day" | tee -a "$OUT/taps.txt"
    adb shell input tap $c; break
  fi
  adb shell input swipe 540 1600 540 900 400; sleep 2
done
sleep 5; pair "$OUT/A0_themes_day"

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 10
pair "$OUT/A1_home_day"
tapf "$OUT/A1_home_day.xml" '^Close$'; sleep 3
adb shell input tap 87 2210; sleep 4; pair "$OUT/A2_drawer_day"
adb shell input tap 87 2210; sleep 2
adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep "DRAWERROW\|DRAWERTREE" "$OUT/logcat_full.txt" | tail -60 > "$OUT/drawer_rows.txt"
wc -l "$OUT/drawer_rows.txt"
head -40 "$OUT/drawer_rows.txt"
