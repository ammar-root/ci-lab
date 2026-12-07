#!/bin/bash
# final130: reach the app's Look settings from the home menu row itself (the left-edge swipe in
# final129 was the system back gesture, which raised "Exit the App?"), dump the live view tree so
# the insert can be aimed at the real host, photograph our row when it shows, then open the bot
# picker and photograph the restyled player cards.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
ROW='السمة العامة'
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
clear_anr() {
  adb shell uiautomator dump /sdcard/a.xml >/dev/null 2>&1
  adb shell cat /sdcard/a.xml > /tmp/anr.xml 2>/dev/null
  if grep -q "isn't responding" /tmp/anr.xml 2>/dev/null; then
    c=$(python3 "$D/ui_tap.py" /tmp/anr.xml "Wait" 2>/dev/null)
    [ -n "$c" ] && adb shell input tap $c && echo "cleared an ANR dialog"
    sleep 3
  fi
}
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
# tap the first text line of a texts file that matches one of the given regexes
tapr() {
  local f=$1 pat line c
  shift
  for pat in "$@"; do
    line=$(grep -m1 -E "$pat" "$f" 2>/dev/null)
    [ -z "$line" ] && continue
    c=$(printf '%s\n' "$line" | sed -nE 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1 \2 \3 \4/p')
    [ -z "$c" ] && continue
    set -- $c
    echo "tap /$pat/ at $(( ($1+$3)/2 )),$(( ($2+$4)/2 ))  <- $line"
    adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 ))
    return 0
  done
  return 1
}
clear_sheet() {
  local i
  for i in 1 2 3 4 5; do
    pair "$OUT/10_first"
    tapf "$OUT/10_first.xml" 'Close' >/dev/null 2>&1 || tapf "$OUT/10_first.xml" 'Beginner' >/dev/null 2>&1 || tapf "$OUT/10_first.xml" 'CONTINUE' >/dev/null 2>&1 || break
    sleep 4
  done
}
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 18
clear_anr
clear_sheet
sleep 2
pair "$OUT/20_home"
cat "$OUT/20_home.xml.txt" | tail -20
# 1) Settings, tapped on the home menu row itself. No edge swipe anywhere: that is the back gesture.
if tapr "$OUT/20_home.xml.txt" '^Settings'; then
  sleep 7
  pair "$OUT/40_settings"
else
  echo "no Settings row on the home menu"
fi
for i in $(seq 1 8); do
  if grep -q 'Board size' "$OUT/40_settings.xml.txt"; then break; fi
  adb shell input swipe 540 1600 540 1000 400; sleep 3
  pair "$OUT/40_settings"
done
adb shell dumpsys activity top > "$OUT/45_viewtree.txt" 2>&1
grep -nE "RecyclerView|Preference|ListView|Fragment\{" "$OUT/45_viewtree.txt" | head -30 > "$OUT/46_hosts.txt"
cat "$OUT/46_hosts.txt"
cp "$OUT/40_settings.png" "$OUT/50_look.png"; cp "$OUT/40_settings.xml.txt" "$OUT/50_look.xml.txt"
if grep -q "$ROW" "$OUT/50_look.xml.txt"; then
  echo "ROW PRESENT"
  tapr "$OUT/50_look.xml.txt" "$ROW" && sleep 6 && pair "$OUT/60_theme_from_row"
else
  echo "ROW ABSENT"
fi
# 2) the bot picker, through the app's own Play screen
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 14
clear_anr
pair "$OUT/70_home2"
tapr "$OUT/70_home2.xml.txt" '^Play Chess' || echo "no Play Chess row"
sleep 6
pair "$OUT/75_play"
cat "$OUT/75_play.xml.txt"
tapr "$OUT/75_play.xml.txt" 'Vs a bot|vs a bot|^Bots|^Bot|Play vs|Computer|^Play' || echo "no bot entry on the play screen"
sleep 7
pair "$OUT/78_after_play"
cat "$OUT/78_after_play.xml.txt" | head -40
tapr "$OUT/78_after_play.xml.txt" 'Vs a bot|vs a bot|^Bots|^Bot|Play vs|Computer' && sleep 7 && pair "$OUT/80_bots"
[ -f "$OUT/80_bots.png" ] || cp "$OUT/78_after_play.png" "$OUT/80_bots.png"
cat "$OUT/80_bots.xml.txt" 2>/dev/null | head -40
adb logcat -d -s Skins:V ChessisSettingsRow:V Players:V '*:S' | tail -30 > "$OUT/85_log.txt" 2>&1
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/90_crash.txt" 2>&1
cat "$OUT/85_log.txt"
