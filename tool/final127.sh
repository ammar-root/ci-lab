#!/bin/bash
# final127: the drawer back to Chessis's own look (skins off), the online theme screen without the
# skin section, and the injected general-theme row in the app's own Look settings.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
THEME=com.chessimprovement.chessis.online.ThemeActivity
LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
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
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 20
clear_anr
for step in 1 2 3 4 5 6; do
  tapf "$OUT/x.xml" 'CONTINUE' >/dev/null 2>&1 || tapf "$OUT/x.xml" 'Continue' >/dev/null 2>&1 || true
  sleep 4
  dump "$OUT/x.xml"
done
clear_anr
pair "$OUT/10_home"
# 1. the drawer, in the default state: Chessis's own colours, nothing of ours
tapf "$OUT/10_home.xml" 'btnOpenLeftMenu' >/dev/null 2>&1 || adb shell input keyevent 4
sleep 4
pair "$OUT/20_drawer"
grep -o 'text="[^"]*"' "$OUT/20_drawer.xml" | head -20 > "$OUT/21_drawer_texts.txt"
# 2. the app's own Look settings, scrolled to Board size, and the row we inject above it
tapf "$OUT/20_drawer.xml" 'Settings' || echo "no Settings row in the drawer"
sleep 6
pair "$OUT/30_settings"
found=0
for i in $(seq 1 10); do
  if grep -q 'Board size' "$OUT/30_settings.xml.txt"; then found=1; break; fi
  adb shell input swipe 540 1600 540 900 400; sleep 3
  pair "$OUT/30_settings"
done
echo "board size on screen: $found"
cp "$OUT/30_settings.png" "$OUT/40_look.png"; cp "$OUT/30_settings.xml" "$OUT/40_look.xml"; cp "$OUT/30_settings.xml.txt" "$OUT/40_look.xml.txt"
if grep -q "$ROW" "$OUT/40_look.xml.txt"; then
  echo "the general-theme row is on the Look screen"
  tapf "$OUT/40_look.xml" "$ROW" && echo "tapped the row"
  sleep 6
  pair "$OUT/50_theme_from_settings"
else
  echo "the general-theme row was NOT found on the Look screen"
fi
# 3. the online theme screen: board colours only, no skin section
adb shell am start -n "$PKG/$LOBBY" >/dev/null 2>&1
sleep 10
clear_anr
pair "$OUT/60_lobby"
for i in 1 2 3 4 5 6; do
  if python3 - "$OUT/60_lobby.xml" <<'PY2'
import re, sys
x = open(sys.argv[1]).read()
for m in re.finditer(r'text="Board colour"[^>]*bounds="\[(\d+),(\d+)\]', x):
    sys.exit(0 if int(m.group(2)) < 1900 else 1)
sys.exit(1)
PY2
  then break; fi
  adb shell input swipe 540 1800 540 1000 500; sleep 3
  pair "$OUT/60_lobby"
done
tapf "$OUT/60_lobby.xml" 'Board colour' || echo "the card was not on the lobby"
sleep 6
pair "$OUT/70_online_theme"
grep -c 'App skin' "$OUT/70_online_theme.xml.txt" > "$OUT/71_skin_section.txt" 2>&1
adb logcat -d -s Skins:V ChessisSettingsRow:V '*:S' | tail -40 > "$OUT/80_log.txt" 2>&1
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/90_crash.txt" 2>&1
cat "$OUT/80_log.txt"
