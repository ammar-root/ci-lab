#!/bin/bash
# final163: two questions. (1) What the offline game screen is made of, and whether a press
# registers on our own turn: a hierarchy dump, then one of our own pieces held down before any move.
# (2) The play screen strip: its capsule now sits above the gesture bar, every cell the same 24 icon.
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
head -30 "$OUT/31_game.xml.txt"
echo "== what the game screen is made of"
adb shell dumpsys activity top > "$OUT/32_hierarchy.txt" 2>&1
wc -l "$OUT/32_hierarchy.txt"
echo "image views: $(grep -c 'ImageView' "$OUT/32_hierarchy.txt")"
grep -m 6 -nE 'ImageView|Square|Board' "$OUT/32_hierarchy.txt" | cut -c1-200
echo "== our own piece, our own turn, held down"
E2=$(grep -m1 -E '^e2, ' "$OUT/31_game.xml.txt" | sed -nE 's/.*\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\1 \2 \3 \4/p')
set -- $E2
X=$(( ($1+$3)/2 )); Y=$(( ($2+$4)/2 ))
echo "e2 at $X,$Y"
ME=$(adb shell input motionevent DOWN $X $Y 2>&1); echo "motionevent: $ME"
HELD=1
case "$ME" in *rror*|*nknown*) HELD=0; echo "no motionevent; holding with a swipe"; adb shell input swipe $X $Y $X $Y 4000 >/dev/null 2>&1 & sleep 1;; esac
sleep 2
pair "$OUT/33_pressed"
[ "$HELD" = "1" ] && adb shell input motionevent UP $X $Y >/dev/null 2>&1
sleep 1
pair "$OUT/34_released"
echo "== do the frames differ?"
md5sum "$OUT/31_game.png" "$OUT/33_pressed.png" "$OUT/34_released.png"
echo "== did the press register?"
diff <(sed 's/\[[0-9,]*\]//g' "$OUT/31_game.xml.txt") <(sed 's/\[[0-9,]*\]//g' "$OUT/33_pressed.xml.txt") | head -8
adb logcat -d -s NoFade:V GameHooks:V '*:S' | tail -20 > "$OUT/35_hook_log.txt"
cat "$OUT/35_hook_log.txt"
echo "== the play screen, its strip above the gesture bar"
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white > "$OUT/launch2.log" 2>&1
sleep 10
pair "$OUT/50_play"
cat "$OUT/50_play.xml.txt"
adb logcat -d -s ChessisOnlineGame:V '*:S' | tail -15 > "$OUT/55_log.txt"
cat "$OUT/55_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/56_crash.txt"
cat "$OUT/56_crash.txt"
echo "== done"
