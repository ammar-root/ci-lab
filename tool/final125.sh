#!/bin/bash
# final120: the redesigned theme screen, a pick from it, and the board it paints.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
THEME=com.chessimprovement.chessis.online.ThemeActivity
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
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
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb shell pm disable-user --user 0 com.android.chrome >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
clear_anr
# the app's own door: the online lobby's board-colour card
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 10
clear_anr
pair "$OUT/05_lobby"
card_high() { python3 - "$1" <<'PY2'
import re, sys
try:
    x = open(sys.argv[1]).read()
except Exception:
    sys.exit(1)
for m in re.finditer(r'text="Board colour"[^>]*bounds="\[(\d+),(\d+)\]', x):
    y = int(m.group(2))
    sys.exit(0 if y < 1900 else 1)
sys.exit(1)
PY2
}
for i in 1 2 3 4 5 6 7 8; do
  if card_high "$OUT/05_lobby.xml"; then break; fi
  adb shell input swipe 540 1800 540 1000 500; sleep 3
  pair "$OUT/05_lobby"
done
sleep 4
pair "$OUT/06_card"
tapf "$OUT/06_card.xml" 'Board colour' || echo "the card was not on the lobby"
sleep 6
pair "$OUT/10_theme"
if ! grep -q 'App theme' "$OUT/10_theme.xml.txt"; then
  echo "the first tap did not open the theme screen, going back and trying once more"
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 3
  pair "$OUT/07_back"
  sleep 3
  pair "$OUT/08_card"
  tapf "$OUT/08_card.xml" 'Board colour' || echo "no card on the second look"
  sleep 6
  pair "$OUT/10_theme"
fi
found=0
for i in 1 2 3 4 5; do
  if grep -q '^Blue ' "$OUT/10_theme.xml.txt"; then found=1; break; fi
  adb shell input swipe 540 1500 540 1150 400; sleep 2
  pair "$OUT/10_theme"
done
[ "$found" = "1" ] && tapf "$OUT/10_theme.xml" "Blue" && echo "tapped Blue"
sleep 4
pair "$OUT/20_picked"
adb shell input swipe 540 1500 540 1150 400; sleep 2
pair "$OUT/25_after_pick"
adb shell cat /data/data/$PKG/shared_prefs/chessis_online.xml > "$OUT/26_prefs.xml" 2>&1
adb shell am force-stop "$PKG" >/dev/null 2>&1
sleep 2
adb shell am start -n "$PKG/$GAME" --es preview pv1 >/dev/null 2>&1
sleep 12
pair "$OUT/30_board"
adb logcat -d -s BoardPalette:V '*:S' | tail -5 | tee "$OUT/50_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 | tee "$OUT/70_crash.txt"
