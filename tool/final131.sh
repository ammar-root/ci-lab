#!/bin/bash
# final131: two things, both from the screen evidence of final130.
#  1) the settings pages are custom LinearLayout fragments (dialog main_settings_dialog, page
#     settings_main), not androidx preferences. Open "Board & pieces" and dump its real view tree
#     and ids so the general-theme row can be inserted above Board size as a plain sibling view.
#  2) the Play screen is a single-bot card, so the picker list is behind "All Bots". Open it and
#     photograph our cards plus the view tree around them.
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
boot_launch() {
  adb shell am force-stop "$PKG" >/dev/null 2>&1
  sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
  sleep 14
  clear_anr
  pair "$1"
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
boot_launch "$OUT/20_home"
clear_sheet
sleep 2
pair "$OUT/20_home"
# 1) Settings -> Board & pieces
tapr "$OUT/20_home.xml.txt" '^Settings' || echo "no Settings row"
sleep 7
pair "$OUT/30_settings"
cat "$OUT/30_settings.xml.txt" | head -30
tapr "$OUT/30_settings.xml.txt" '^Board &' || echo "no Board & pieces section"
sleep 7
pair "$OUT/60_board"
cat "$OUT/60_board.xml.txt" | head -40
for i in $(seq 1 5); do
  if grep -q 'Board size' "$OUT/60_board.xml.txt"; then break; fi
  adb shell input swipe 540 1600 540 1000 400; sleep 3
  pair "$OUT/60_board"
done
adb shell dumpsys activity top > "$OUT/65_viewtree.txt" 2>&1
grep -nE "board_size|Board size|Preference|RecyclerView|Fragment\{" "$OUT/65_viewtree.txt" | head -40 > "$OUT/66_hosts.txt"
cat "$OUT/66_hosts.txt"
cp "$OUT/60_board.png" "$OUT/68_board_final.png"; cp "$OUT/60_board.xml.txt" "$OUT/68_board_final.xml.txt"
if grep -q "$ROW" "$OUT/68_board_final.xml.txt"; then echo "ROW PRESENT"; else echo "ROW ABSENT"; fi
# 2) Play Chess -> All Bots, with our cards
boot_launch "$OUT/70_home2"
tapr "$OUT/70_home2.xml.txt" '^Play Chess' || echo "no Play Chess row"
sleep 7
pair "$OUT/75_play"
tapr "$OUT/75_play.xml.txt" '^All Bots' || echo "no All Bots button"
sleep 7
pair "$OUT/80_allbots"
cat "$OUT/80_allbots.xml.txt" | head -40
adb shell dumpsys activity top > "$OUT/85_viewtree_allbots.txt" 2>&1
grep -nE "ammar.players|RecyclerView|HorizontalScrollView|ImageView|Rating|bot" "$OUT/85_viewtree_allbots.txt" | head -40 > "$OUT/86_allbots_hosts.txt"
cat "$OUT/86_allbots_hosts.txt"
adb logcat -d -s Skins:V ChessisSettingsRow:V Players:V '*:S' | tail -30 > "$OUT/90_log.txt" 2>&1
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/95_crash.txt" 2>&1
cat "$OUT/90_log.txt"
