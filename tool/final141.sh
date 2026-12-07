#!/bin/bash
# final141: reach the bot picker and photograph the player cards (flat cards and the glass pass), walking the
# path with dumps at every step so a wrong guess still shows where it stopped. final133: prove the general-theme row, with a patient first-run onboarding clear. Settings -> Board & pieces, wait for the polled insert to
# land, photograph the page with the row between Board Themes and Board size, tap the row and
# photograph the screen it opens. Then All Bots for the cards.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
ROW='General theme'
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

# --- bot picker: home -> Play -> Bots -> a bot, dumping at each step
pair "$OUT/93_home_for_bots"
tapany "$OUT/93_home_for_bots.xml.txt" '^Play' '^New game' '^Play Chess' && sleep 8
pair "$OUT/93a_play"
tapany "$OUT/93a_play.xml.txt" '^Bots' '^Play bots' '^Bot' && sleep 8
pair "$OUT/93b_bots"
if ! grep -q 'Real players' "$OUT/93b_bots.xml.txt"; then
  tapany "$OUT/93b_bots.xml.txt" '^Play' '^Bots' '^New game' && sleep 6
  pair "$OUT/93c_bots"
fi
grep -q 'Real players' "$OUT/93b_bots.xml.txt" "$OUT/93c_bots.xml.txt" 2>/dev/null && echo "PLAYER CARDS PRESENT" || echo "PLAYER CARDS NOT FOUND"
cp "$OUT/93b_bots.png" "$OUT/94_bot_cards.png" 2>/dev/null
cp "$OUT/93b_bots.xml.txt" "$OUT/94_bot_cards.xml.txt" 2>/dev/null
adb logcat -d -s Players:V ChessisGlass:V '*:S' | tail -20 > "$OUT/94_players_log.txt" 2>&1
cat "$OUT/94_players_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/94_crash.txt" 2>&1
cat "$OUT/94_crash.txt"
