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

# the themes screen: orbit and hero first, then the whole list, then each palette picked
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 10; pair "$OUT/90_themes_night"

# find a row by its label: dump, look, swipe up, repeat
findtap() {
  for k in 1 2 3 4 5 6 7 8 9 10; do
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb shell cat /sdcard/u.xml > "$OUT/find.xml"
    python3 "$D/ui_texts.py" "$OUT/find.xml" > "$OUT/find.xml.txt" 2>/dev/null
    if grep -qiE "$1" "$OUT/find.xml.txt"; then
      python3 "$D/ui_tap.py" "$OUT/find.xml" "$1" > "$OUT/tapc.txt" 2>/dev/null
      c=$(cat "$OUT/tapc.txt"); echo "tap $c /$1/ at try $k" | tee -a "$OUT/taps.txt"
      [ -n "$c" ] && adb shell input tap $c && return 0
    fi
    adb shell input swipe 540 1600 540 900 400; sleep 2
  done
  echo "NOT FOUND /$1/" | tee -a "$OUT/taps.txt"; return 1
}

for pair_name in "Midnight Fern:95_themes_fern" "Blue Glass:96_themes_blueglass" "Gold & Luxury Brown:97_themes_goldbrown" "Golden Grove:98_themes_goldengrove" "Ivory Sun:9F_themes_ivory" "Violet Crown:9G_themes_violet"; do
  label="${pair_name%%:*}"; shot="${pair_name##*:}"
  adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
  sleep 6
  findtap "$label" && { sleep 3; pair "$OUT/$shot"; }
done

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 8
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/91_list_a"
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/92_list_b"
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/93_list_c"
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/94_list_d"
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/99_list_e"

adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" --es lang ar >/dev/null 2>&1
sleep 10; pair "$OUT/9B_themes_ar"
adb shell input swipe 540 1600 540 900 400; sleep 2; pair "$OUT/9C_themes_ar_list"

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 8; pair "$OUT/9D_home_themed"
tapf "$OUT/9D_home_themed.xml" '^Close$'; sleep 4
adb shell input tap 87 2210; sleep 3; pair "$OUT/9E_drawer_themed"

# day mode: the drawer and the settings sheet are the screens that were unreadable before
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" >/dev/null 2>&1
sleep 8
findtap 'Liquid glass .day.' && { sleep 5; pair "$OUT/A0_themes_day"; }
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 9
pair "$OUT/A1_home_day"
tapf "$OUT/A1_home_day.xml" '^Close$'; sleep 3
adb shell input tap 87 2210; sleep 3; pair "$OUT/A2_drawer_day"
tapf "$OUT/A2_drawer_day.xml" '^Settings$' && { sleep 8; pair "$OUT/A3_settings_day"; }
tapf "$OUT/A3_settings_day.xml" '^Board & pieces$' && { sleep 8; pair "$OUT/A4_board_pieces_day"; }
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.ThemeActivity" --es lang ar >/dev/null 2>&1
sleep 8
findtap 'Liquid glass .day.' && { sleep 5; pair "$OUT/A5_themes_day_ar"; }
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 8; pair "$OUT/A6_home_day_ar"
tapf "$OUT/A6_home_day_ar.xml" '^Close$'; sleep 3
adb shell input tap 87 2210; sleep 3; pair "$OUT/A7_drawer_day_ar"

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
grep -E "Skins|OnlineTheme|ThemeActivity" "$OUT/logcat_full.txt" | tail -80 > "$OUT/logcat_skin.txt"
tail -15 "$OUT/logcat_skin.txt"
