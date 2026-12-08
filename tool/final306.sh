# final306: per-theme drawer sweep, system error dialogs hidden, fewer retries
# final304: per-theme drawer sweep, skin chosen by intent extra with ANR dismissal and a drawer-open gate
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


adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
pair "$OUT/89_home"
tapf "$OUT/89_home.xml" '^Close$'; sleep 3

# one drawer frame per theme, with the onboarding dialog cleared first and the skin proved in the log
SKINS="chessis light chesscom modern liquidglass liquidglassday ios wooden electric midnightfern blueglass goldbrown goldengrove olive copperdusk royalcurrent tealharbour slateember forestvault dustrose indigohour crimsonseal ivorysun oxbloodledger petrolnight violetcrown"
UID=$(adb shell dumpsys package $PKG 2>/dev/null | grep -m1 -o 'userId=[0-9]*' | cut -d= -f2 | tr -d '\r')
echo "app uid [$UID]"

settheme() {
  printf '<map><string name="skin">%s</string></map>' "$1" > /tmp/skin.xml
  printf '<map><string name="theme">%s</string></map>' "$1" > /tmp/theme.xml
  adb push /tmp/skin.xml /data/data/$PKG/shared_prefs/ammar_skin.xml >/dev/null 2>&1
  adb push /tmp/theme.xml /data/data/$PKG/shared_prefs/ammar_theme.xml >/dev/null 2>&1
  [ -n "$UID" ] && adb shell "chown $UID:$UID /data/data/$PKG/shared_prefs/ammar_skin.xml /data/data/$PKG/shared_prefs/ammar_theme.xml" >/dev/null 2>&1
  adb shell "chmod 660 /data/data/$PKG/shared_prefs/ammar_skin.xml /data/data/$PKG/shared_prefs/ammar_theme.xml" >/dev/null 2>&1
  echo "$1" >> /tmp/set_skins.txt
}

# dismiss any "isn't responding" system dialog (launcher ANRs under emulator load)
dismiss_anr() {
  for k in 1 2; do
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb shell cat /sdcard/u.xml > "$OUT/a.xml"
    if grep -qi "isn.t responding\|Not responding" "$OUT/a.xml"; then
      c=$(python3 "$D/ui_tap.py" "$OUT/a.xml" '^Wait$' 2>/dev/null)
      [ -z "$c" ] && c=$(python3 "$D/ui_tap.py" "$OUT/a.xml" '^Close app$' 2>/dev/null)
      [ -z "$c" ] && c="540 1140"
      echo "anr dismiss at $c" | tee -a "$OUT/taps.txt"
      adb shell input tap $c; sleep 2
    else
      return 0
    fi
  done
}

# clear the onboarding level dialog with its own close control
clear_dialogs() {
  for k in 1 2 3; do
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb shell cat /sdcard/u.xml > "$OUT/d.xml"
    python3 "$D/ui_texts.py" "$OUT/d.xml" > "$OUT/d.txt" 2>/dev/null
    if grep -qi "what.s your level" "$OUT/d.txt"; then
      c=$(python3 "$D/ui_tap.py" "$OUT/d.xml" '^Close$' 2>/dev/null)
      [ -z "$c" ] && c=$(python3 "$D/ui_tap.py" "$OUT/d.xml" '^.*Close.*$' 2>/dev/null)
      [ -z "$c" ] && c="1006 1907"
      echo "clear dialog at $c" | tee -a "$OUT/taps.txt"
      adb shell input tap $c; sleep 3
    else
      return 0
    fi
  done
}

drawer_open() {
  for k in 1 2; do
    dismiss_anr
    clear_dialogs >/dev/null 2>&1
    adb shell input tap 87 2210; sleep 4
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb shell cat /sdcard/u.xml > "$OUT/w.xml"
    if grep -q "drawer_layout\|nav_header_name" "$OUT/w.xml"; then echo "drawer open (try $k)" | tee -a "$OUT/taps.txt"; return 0; fi
    echo "drawer NOT open (try $k)" | tee -a "$OUT/taps.txt"
  done
  return 1
}

adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
dismiss_anr
clear_dialogs
drawer_open
pair "$OUT/T00_probe"
adb shell input tap 87 2210; sleep 2

for s in $SKINS; do
  settheme "$s"
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 1
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin "$s" >/dev/null 2>&1
  sleep 7
  drawer_open
  pair "$OUT/T_$s"
  adb shell input tap 87 2210; sleep 1
done

adb logcat -d > "$OUT/logcat_full.txt" 2>&1
echo "== skins the app actually painted:"
grep -o "painted MainActivity with [a-z]*" "$OUT/logcat_full.txt" | sort -u
