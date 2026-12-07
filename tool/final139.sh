#!/bin/bash
# final139: row in English, open Themes, straight swipes across the middle, then switch the app locale to
# Arabic and photograph the same settings page reading the Arabic row. final133: prove the general-theme row, with a patient first-run onboarding clear. Settings -> Board & pieces, wait for the polled insert to
# land, photograph the page with the row between Board Themes and Board size, tap the row and
# photograph the screen it opens. Then All Bots for the cards.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
ROW='General theme'
AR_ROW='السمة العامة'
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
tapany() {
  local f=$1; shift
  local pat
  for pat in "$@"; do tapf "$f" "$pat" && return 0; done
  return 1
}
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
  for i in $(seq 1 14); do
    pair "$OUT/10_first"
    if grep -q '^Settings' "$OUT/10_first.xml.txt"; then echo "onboard: home reached on pass $i"; return 0; fi
    if grep -q 'Updating to' "$OUT/10_first.xml.txt"; then echo "onboard: engine update still running"; sleep 6; continue; fi
    if tapf "$OUT/10_first.xml" 'Close'; then echo "onboard: closed a sheet"; sleep 6; continue; fi
    if tapf "$OUT/10_first.xml" 'CONTINUE'; then echo "onboard: continued"; sleep 6; continue; fi
    if tapf "$OUT/10_first.xml" 'Beginner'; then echo "onboard: picked a level"; sleep 6; continue; fi
    echo "onboard: nothing to tap on pass $i"; sleep 5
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
sleep 25
clear_anr
clear_sheet
sleep 2
pair "$OUT/20_home"
tapr "$OUT/20_home.xml.txt" '^Settings' || echo "no Settings row"
sleep 7
pair "$OUT/30_settings"
tapr "$OUT/30_settings.xml.txt" '^Board &' || echo "no Board & pieces section"
sleep 12
pair "$OUT/60_board"
for i in 1 2 3 4 5 6; do
  if grep -q "$ROW" "$OUT/60_board.xml.txt"; then break; fi
  sleep 4
  pair "$OUT/60_board"
done
cp "$OUT/60_board.png" "$OUT/68_board_final.png"; cp "$OUT/60_board.xml.txt" "$OUT/68_board_final.xml.txt"
if grep -q "$ROW" "$OUT/68_board_final.xml.txt"; then
  echo "ROW PRESENT"
  tapr "$OUT/68_board_final.xml.txt" "$ROW" && sleep 7 && pair "$OUT/70_theme_from_row"
else
  echo "ROW ABSENT"
fi
adb shell dumpsys activity top > "$OUT/75_viewtree.txt" 2>&1
grep -nE "Preference|recycler_view|Fragment\{" "$OUT/75_viewtree.txt" | head -20 > "$OUT/76_hosts.txt"
adb logcat -d -s ChessisSettingsRow:V Skins:V Players:V '*:S' | tail -40 > "$OUT/85_log.txt" 2>&1
cat "$OUT/85_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/90_crash.txt" 2>&1
cat "$OUT/90_crash.txt"

pair "$OUT/71_before_swipe"
if ! grep -q '^Themes' "$OUT/71_before_swipe.xml.txt"; then
  echo "themes screen not up, retrying the row"
  tapr "$OUT/68_board_final.xml.txt" "$ROW" && sleep 8 && pair "$OUT/71_before_swipe"
fi
grep -q '^Themes' "$OUT/71_before_swipe.xml.txt" || { echo "THEMES SCREEN NOT UP"; cat "$OUT/71_before_swipe.xml.txt"; exit 1; }
WM=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
W=${WM%x*}; H=${WM#*x}
DENS=$(adb shell wm density | grep -oE '[0-9]+' | tail -1)
[ -z "$DENS" ] && DENS=440
CY=$(( H/2 - 14*DENS/160 ))
if [ "$W" -lt "$H" ]; then MIN=$W; else MIN=$H; fi
R=$(( 40*MIN/100 ))
echo "screen ${W}x${H} density ${DENS} centre-y ${CY} ring radius ${R}"
adb shell rm -f /sdcard/orbit.mp4
adb shell screenrecord --bit-rate 6000000 --time-limit 18 /sdcard/orbit.mp4 &
REC=$!
sleep 3
echo "straight horizontal swipe across the middle"
adb shell input swipe $((W/2 - R)) $CY $((W/2 + R)) $CY 700
sleep 3
pair "$OUT/73_after_h_swipe"
echo "straight vertical swipe across the middle"
adb shell input swipe $((W/2)) $((CY + R)) $((W/2)) $((CY - R)) 700
sleep 3
pair "$OUT/74_after_v_swipe"
wait $REC
adb pull /sdcard/orbit.mp4 "$OUT/orbit.mp4" >/dev/null 2>&1
ls -l "$OUT/orbit.mp4"
adb logcat -d -s Themes:V '*:S' | tail -25 > "$OUT/86_themes_log.txt" 2>&1
cat "$OUT/86_themes_log.txt"
adb shell input tap 84 217
sleep 6
pair "$OUT/80_settings_back"
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/81_locale_cmd.txt" 2>&1
cat "$OUT/81_locale_cmd.txt"
sleep 8
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 12
for i in 1 2 3 4 5 6 7 8; do
  pair "$OUT/82_after_locale"
  if grep -q 'Board Themes' "$OUT/82_after_locale.xml.txt"; then echo "on the board page already"; break; fi
  if tapf "$OUT/82_after_locale.xml" 'Got it'; then echo "cleared the fullscreen tip"; sleep 4; continue; fi
  if tapf "$OUT/82_after_locale.xml" 'Close'; then echo "closed a sheet"; sleep 4; continue; fi
  if tapany "$OUT/82_after_locale.xml" '^Settings' '^الإعدادات'; then echo "opened settings"; sleep 6; continue; fi
  if tapany "$OUT/82_after_locale.xml" '^Board &' '^الرقعة'; then echo "opened board and pieces"; sleep 8; continue; fi
  sleep 4
done
pair "$OUT/84_ar_board"
for i in 1 2 3 4 5 6; do
  if grep -q "$AR_ROW" "$OUT/84_ar_board.xml.txt"; then break; fi
  adb shell input swipe 540 1400 540 900 300
  sleep 4
  pair "$OUT/84_ar_board"
done
cat "$OUT/84_ar_board.xml.txt"
if grep -q "$AR_ROW" "$OUT/84_ar_board.xml.txt"; then
  echo "ARABIC ROW PRESENT"
  cp "$OUT/84_ar_board.png" "$OUT/88_ar_board_final.png"
  cp "$OUT/84_ar_board.xml.txt" "$OUT/88_ar_board_final.xml.txt"
  tapr "$OUT/88_ar_board_final.xml.txt" "$AR_ROW" && sleep 8 && pair "$OUT/89_ar_theme"
else
  echo "ARABIC ROW ABSENT"
fi
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/92_crash_after_locale.txt" 2>&1
cat "$OUT/92_crash_after_locale.txt"
