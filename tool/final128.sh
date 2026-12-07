#!/bin/bash
# final128: the navy tile icon in the drawer (light and dark system theme), the drawer back in
# Chessis's own look, and the injected general-theme row in the app's own Look settings.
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
# 1. the launcher icon, light then dark system theme
adb shell cmd uimode night no >/dev/null 2>&1; sleep 3
adb shell input swipe 540 2100 540 400 250 >/dev/null 2>&1; sleep 4
pair "$OUT/10_drawer_light"
for i in 1 2 3 4 5; do
  if grep -qi 'Sacrifice' "$OUT/10_drawer_light.xml.txt"; then break; fi
  adb shell input swipe 540 1800 540 900 300 >/dev/null 2>&1; sleep 3
  pair "$OUT/10_drawer_light"
done
adb shell cmd uimode night yes >/dev/null 2>&1; sleep 5
pair "$OUT/20_drawer_dark"
for i in 1 2 3 4 5; do
  if grep -qi 'Sacrifice' "$OUT/20_drawer_dark.xml.txt"; then break; fi
  adb shell input swipe 540 1800 540 900 300 >/dev/null 2>&1; sleep 3
  pair "$OUT/20_drawer_dark"
done
adb shell cmd uimode night no >/dev/null 2>&1; sleep 3
# 2. the app itself: onboarding, then the drawer in its default look
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 18
clear_anr
pair "$OUT/30_first"
for step in 1 2 3 4 5 6 7 8; do
  tapf "$OUT/30_first.xml" 'Close' >/dev/null 2>&1 && { echo "closed the level sheet"; sleep 4; pair "$OUT/30_first"; continue; }
  tapf "$OUT/30_first.xml" 'CONTINUE' >/dev/null 2>&1 && { sleep 4; pair "$OUT/30_first"; continue; }
  tapf "$OUT/30_first.xml" 'Continue' >/dev/null 2>&1 && { sleep 4; pair "$OUT/30_first"; continue; }
  tapf "$OUT/30_first.xml" 'Beginner' >/dev/null 2>&1 && { sleep 5; pair "$OUT/30_first"; continue; }
  break
done
sleep 3
pair "$OUT/40_home"
tapf "$OUT/40_home.xml" 'btnOpenLeftMenu' >/dev/null 2>&1 || adb shell input keyevent 4
sleep 4
pair "$OUT/50_drawer"
# 3. Settings -> Look, and the row we inject above Board size
tapf "$OUT/50_drawer.xml" 'Settings' || echo "no Settings row in the drawer"
sleep 7
pair "$OUT/60_settings"
found=0
for i in $(seq 1 10); do
  if grep -q 'Board size' "$OUT/60_settings.xml.txt"; then found=1; break; fi
  adb shell input swipe 540 1600 540 900 400; sleep 3
  pair "$OUT/60_settings"
done
echo "board size on screen: $found"
cp "$OUT/60_settings.png" "$OUT/70_look.png"; cp "$OUT/60_settings.xml" "$OUT/70_look.xml"; cp "$OUT/60_settings.xml.txt" "$OUT/70_look.xml.txt"
if grep -q "$ROW" "$OUT/70_look.xml.txt"; then
  echo "the general-theme row is on the Look screen"
  tapf "$OUT/70_look.xml" "$ROW" && echo "tapped the row"
  sleep 6
  pair "$OUT/80_theme_from_settings"
else
  echo "the general-theme row was NOT found on the Look screen"
fi
adb logcat -d -s Skins:V ChessisSettingsRow:V '*:S' | tail -40 > "$OUT/85_log.txt" 2>&1
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/90_crash.txt" 2>&1
cat "$OUT/85_log.txt"
