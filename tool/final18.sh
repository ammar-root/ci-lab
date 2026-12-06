#!/bin/bash
# Reference + repro run.
#  1. The app's own OFFLINE game screen, in English: open the drawer, tap "Play chess",
#     frame it. This is the screen the online screen has to look like.
#  2. The Arabic regression: switch the app to Arabic, reopen, frame the main screen and the
#     drawer, and keep the ChessisDrawer logcat so we can see whether our layer ran at all.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"

tap_text() { # $1 xml, $2 regex
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
try:
    x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
except Exception:
    sys.exit(0)
for m in re.finditer(r'text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    if re.search(sys.argv[2], m.group(1)):
        a, b, c, d = map(int, m.groups()[1:])
        print((a + c) // 2, (b + d) // 2)
        break
PY
)
  if [ -n "$coords" ]; then
    echo "tap $coords for /$2/"
    adb shell input tap $coords
    return 0
  fi
  echo "no view matching /$2/"
  return 1
}

dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3

# ---------- 1. English: offline game screen ----------
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 14
adb exec-out screencap -p > "$OUT/01_main_en.png"
adb shell input swipe 3 900 680 900 250; sleep 3
adb exec-out screencap -p > "$OUT/02_drawer_en.png"
dump_ui "$OUT/02_drawer_en.xml"
adb shell input keyevent 4; sleep 2
adb shell input swipe 3 900 680 900 250; sleep 2
dump_ui "$OUT/03_drawer_en2.xml"
tap_text "$OUT/03_drawer_en2.xml" '^Play chess$|^العب الشطرنج$' || tap_text "$OUT/02_drawer_en.xml" '^Play chess$'
sleep 12
adb exec-out screencap -p > "$OUT/04_offline_1.png"
dump_ui "$OUT/04_offline_1.xml"
# if a bot list is showing, pick the first bot card we can see
tap_text "$OUT/04_offline_1.xml" '^Layla$|^Diego$' && { sleep 12; adb exec-out screencap -p > "$OUT/05_offline_2.png"; dump_ui "$OUT/05_offline_2.xml"; }
adb logcat -d | grep -E "ChessisDrawer|ChessisPlayers|ChessisOnline|ChessisBoard|AndroidRuntime|FATAL" | tail -60 > "$OUT/log_en.txt"

# ---------- 2. Arabic ----------
adb shell "cmd locale set-app-locales $PKG --locales ar-EG" > "$OUT/locale_cmd.txt" 2>&1
adb shell ls /data/data/$PKG/shared_prefs > "$OUT/prefs_list.txt" 2>&1
for f in $(adb shell ls /data/data/$PKG/shared_prefs 2>/dev/null | tr -d '\r'); do
  adb shell cat "/data/data/$PKG/shared_prefs/$f" > "$OUT/pref_${f}" 2>/dev/null
done
adb shell am force-stop "$PKG"; sleep 2
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 14
adb exec-out screencap -p > "$OUT/06_main_ar.png"
adb shell input swipe 3 900 680 900 250; sleep 3
adb exec-out screencap -p > "$OUT/07_drawer_ar.png"
dump_ui "$OUT/07_drawer_ar.xml"
tap_text "$OUT/07_drawer_ar.xml" '^العب الشطرنج$' && { sleep 12; adb exec-out screencap -p > "$OUT/08_offline_ar.png"; dump_ui "$OUT/08_offline_ar.xml"; }
adb logcat -d | grep -E "ChessisDrawer|ChessisPlayers|ChessisOnline|AndroidRuntime|FATAL|Resource|Locale" | tail -80 > "$OUT/log_ar.txt"
adb logcat -d > "$OUT/log_full_ar.txt"
exit 0
