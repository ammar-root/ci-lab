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

# the themes screen: orbit and hero first, then the whole list by scrolling it
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 9; pair "$OUT/90_themes_night"
adb shell input swipe 540 1700 540 700 300; sleep 3; pair "$OUT/91_themes_night_list"
adb shell input swipe 540 1700 540 700 300; sleep 3; pair "$OUT/92_themes_night_list2"
adb shell input swipe 540 1700 540 700 300; sleep 3; pair "$OUT/93_themes_night_list3"
adb shell input swipe 540 1700 540 700 300; sleep 3; pair "$OUT/94_themes_night_list4"

# each new palette: pick it in the list, photograph the hero it produces
for pair_name in "Midnight Fern:95_themes_fern" "Blue Glass:96_themes_blueglass" "Gold & Luxury Brown:97_themes_goldbrown" "Golden Grove:98_themes_goldengrove"; do
  label="${pair_name%%:*}"; shot="${pair_name##*:}"
  adb shell input swipe 540 700 540 1900 300; sleep 1
  adb shell input swipe 540 700 540 1900 300; sleep 1
  adb shell input swipe 540 700 540 1900 300; sleep 1
  adb shell input swipe 540 700 540 1900 300; sleep 2
  tapf "$OUT/90_themes_night.xml" "$label" && { sleep 4; pair "$OUT/$shot"; }
done

# the list again after the picks, so every row's name and description is legible
adb shell input swipe 540 1700 540 700 300; sleep 2; pair "$OUT/99_themes_list_after"

# day mode
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 6
adb shell input swipe 540 1700 540 700 300; sleep 2
tapf "$OUT/99_themes_list_after.xml" 'Liquid Glass \(day\)' && { sleep 6; pair "$OUT/9A_themes_day"; }

# arabic
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" --es lang ar >/dev/null 2>&1
sleep 9; pair "$OUT/9B_themes_ar"
adb shell input swipe 540 1700 540 700 300; sleep 3; pair "$OUT/9C_themes_ar_list"

# a whole app screen in one of the new palettes
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 8; pair "$OUT/9D_home_themed"
tapf "$OUT/9D_home_themed.xml" '^Close$'; sleep 4
adb shell input tap 87 2210; sleep 3; pair "$OUT/9E_drawer_themed"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "Skins|SkinsBG|OnlineTheme|ThemeActivity" "$OUT/logcat_full.txt" | tail -100 > "$OUT/logcat_skin.txt"
tail -20 "$OUT/logcat_skin.txt"
