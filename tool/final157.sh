#!/bin/bash
# final156: a pressed piece stays opaque, and the eval bar is on the game. final139: row in English, open Themes, straight swipes across the middle, then switch the app locale to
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

menu() {
  local i
  for i in 1 2 3; do
    pair "$1"
    grep -q '^Settings' "$1.xml.txt" && { echo "menu open"; return 0; }
    tapf "$1.xml" 'Open menu' && { sleep 3; continue; }
    echo "no Open menu control"; return 1
  done
}



menu "$OUT/20_home"
tapr "$OUT/20_home.xml.txt" 'Play Chess' && sleep 10
pair "$OUT/30_play"
tapr "$OUT/30_play.xml.txt" 'PLAY NEW GAME' && sleep 12
pair "$OUT/31_game"
echo "== the board, the eval bar"
grep -v "empty\|pawn\|rook\|knight\|bishop\|queen\|king" "$OUT/31_game.xml.txt" | head -20
E2=$(grep -m1 -E '^e2, ' "$OUT/31_game.xml.txt" | sed -nE 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1 \2 \3 \4/p')
set -- $E2
X=$(( ($1+$3)/2 )); Y=$(( ($2+$4)/2 ))
echo "e2 centre $X,$Y"
echo "== hold the piece down"
HELD=0
ME=$(adb shell input motionevent DOWN $X $Y 2>&1)
echo "motionevent DOWN: $ME"
case "$ME" in
  *rror*|*nknown*|*sage*) echo "no motionevent; holding with a long swipe instead"; adb shell input swipe $X $Y $X $Y 6000 & ;;
  *) HELD=1 ;;
esac
sleep 2
pair "$OUT/32_pressed"
if [ "$HELD" = "1" ]; then adb shell input motionevent UP $X $Y; fi
sleep 2
pair "$OUT/33_after"
echo "== did the piece change while pressed"
if cmp -s "$OUT/31_game.png" "$OUT/32_pressed.png"; then echo "PROOF: 31_game.png and 32_pressed.png are byte-identical - the piece did not fade"; else echo "NOTE: 31_game.png and 32_pressed.png differ"; fi
adb logcat -d -s NoFade:V GameEvalBar:V GameHooks:V '*:S' | tail -40 > "$OUT/34_hook_log.txt" 2>&1
cat "$OUT/34_hook_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/35_crash.txt" 2>&1
cat "$OUT/35_crash.txt"
echo "== more options, then play settings"
tapr "$OUT/31_game.xml.txt" 'More options' && sleep 4
pair "$OUT/40_more"
cat "$OUT/40_more.xml.txt"
tapr "$OUT/40_more.xml.txt" 'Play Settings' && sleep 5
pair "$OUT/41_playsettings"
cat "$OUT/41_playsettings.xml.txt"
echo "== done"
