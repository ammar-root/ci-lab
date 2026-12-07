#!/bin/bash
# final146: the bot picker with our player cards. final139: row in English, open Themes, straight swipes across the middle, then switch the app locale to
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

# The app's home is the menu panel over the board. If the panel is shut, open it from the bottom bar.
menu() {
  local i
  for i in 1 2 3; do
    pair "$1"
    grep -q '^Settings' "$1.xml.txt" && { echo "menu open"; return 0; }
    if tapf "$1.xml" 'Open menu'; then sleep 3; continue; fi
    echo "no Open menu control"; return 1
  done
}


menu "$OUT/20_home"
tapany "$OUT/20_home.xml.txt" '^Play Chess' '^Play chess' && sleep 8
pair "$OUT/21_play"
grep -v "empty\|pawn\|rook\|knight\|bishop\|queen\|king" "$OUT/21_play.xml.txt" | head -25
for pat in '^Bots' '^Play vs' '^Computer' '^Choose' '^Select' '^Play' '^Bot'; do
  if tapany "$OUT/21_play.xml.txt" "$pat"; then echo "tapped $pat"; sleep 8; break; fi
done
pair "$OUT/22_bots"
if ! grep -q 'Carlsen\|Kasparov\|Real players\|ammar.players' "$OUT/22_bots.xml.txt"; then
  tapany "$OUT/22_bots.xml.txt" '^Bots' '^Play vs' '^Computer' '^Choose' '^Bot' && sleep 8
  pair "$OUT/23_bots"
fi
grep -v "empty\|pawn\|rook\|knight\|bishop\|queen\|king" "$OUT/22_bots.xml.txt" | head -30
grep -q 'Carlsen\|Kasparov\|Fischer\|Real players' "$OUT/22_bots.xml.txt" "$OUT/23_bots.xml.txt" 2>/dev/null && echo "PLAYER CARDS PRESENT" || echo "PLAYER CARDS NOT FOUND"
adb logcat -d -s Players:V ChessisGlass:V '*:S' | tail -20 > "$OUT/24_players_log.txt" 2>&1
cat "$OUT/24_players_log.txt"
