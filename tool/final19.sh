#!/bin/bash
# 1. The app's own offline game screen + the bot picker, in English, framed and dumped.
# 2. The Arabic path the way a person switches language: the system language, not a per-app
#    locale. Then reopen the app and keep the ChessisDrawer logcat.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"

dump_ui() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; }
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'text="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    t = m.group(1).strip()
    if t:
        print('%s | [%s,%s][%s,%s]' % (t, m.group(2), m.group(3), m.group(4), m.group(5)))
PY
}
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
  [ -n "$coords" ] || { echo "no view for /$2/"; return 1; }
  echo "tap $coords for /$2/"; adb shell input tap $coords
}
clear_dialogs() {
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1
  adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
  adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
}
front() { adb shell dumpsys activity activities 2>/dev/null | grep -m2 -E "mResumedActivity|topResumedActivity" > "$1"; cat "$1"; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1

# ---------- English: offline game screen and the bot picker ----------
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
clear_dialogs
adb exec-out screencap -p > "$OUT/01_main_en.png"
adb shell input swipe 3 900 680 900 250; sleep 3
dump_ui "$OUT/02_drawer_en.xml"; texts "$OUT/02_drawer_en.xml"
adb exec-out screencap -p > "$OUT/02_drawer_en.png"
tap_text "$OUT/02_drawer_en.xml" '^Play chess$' && { sleep 14; clear_dialogs; adb exec-out screencap -p > "$OUT/10_offline.png"; dump_ui "$OUT/10_offline.xml"; texts "$OUT/10_offline.xml"; front "$OUT/10_front.txt"; }
# a bot card in the picker: any of the app's own bots
tap_text "$OUT/10_offline.xml" '^(Layla|Diego|Aino|Leni|Nikos|Teo)$' && { sleep 4; adb exec-out screencap -p > "$OUT/11_picker.png"; dump_ui "$OUT/11_picker.xml"; texts "$OUT/11_picker.xml"; }
adb logcat -d | grep -E "ChessisDrawer|ChessisPlayers|ChessisOnline" | tail -40 > "$OUT/log_en.txt"

# ---------- the app's own Settings screen, looking for a language row ----------
clear_dialogs
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 8
clear_dialogs
adb shell input swipe 3 900 680 900 250; sleep 3
dump_ui "$OUT/03_drawer_en2.xml"; texts "$OUT/03_drawer_en2.xml"
tap_text "$OUT/03_drawer_en2.xml" '^Settings$' && { sleep 6; dump_ui "$OUT/12_settings.xml"; texts "$OUT/12_settings.xml"; adb exec-out screencap -p > "$OUT/12_settings.png"; }
adb shell input keyevent 4; sleep 2

# ---------- Arabic, the way a person changes the phone language ----------
adb shell "settings put system system_locales ar-EG" > "$OUT/syslocale.txt" 2>&1
adb shell "getprop persist.sys.locale" >> "$OUT/syslocale.txt" 2>&1
sleep 8
adb shell am force-stop "$PKG"; sleep 3
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 20
clear_dialogs
adb exec-out screencap -p > "$OUT/06_main_ar_sys.png"
adb shell input swipe 3 900 680 900 250; sleep 4
dump_ui "$OUT/07_drawer_ar_sys.xml"; texts "$OUT/07_drawer_ar_sys.xml"
adb exec-out screencap -p > "$OUT/07_drawer_ar_sys.png"
front "$OUT/07_front_ar.txt"
adb logcat -d | grep -E "ChessisDrawer|AndroidRuntime|FATAL" | tail -60 > "$OUT/log_ar_sys.txt"
adb logcat -d > "$OUT/log_full_ar.txt"
exit 0
