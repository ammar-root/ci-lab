#!/bin/bash
# live37 proof: the launcher icon and name, our drawer in English, then the language switch the
# way Ammar did it, then our drawer again in Arabic. Frames plus the ChessisDrawer log.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }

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
clear_dialogs() {
  adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1
  adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
  adb shell input keyevent 4 >/dev/null 2>&1; sleep 1
}

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
adb shell settings put global transition_animation_scale 0 >/dev/null 2>&1

# ---------- the launcher: icon and name ----------
adb shell input keyevent 3 >/dev/null 2>&1; sleep 8
adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1
adb shell input swipe 540 1400 540 500 300; sleep 3
adb exec-out screencap -p > "$OUT/00_home.png"
adb shell uiautomator dump /sdcard/h.xml >/dev/null 2>&1; adb shell cat /sdcard/h.xml > "$OUT/00_home.xml"; texts "$OUT/00_home.xml"
grep -q "Sacrifice" "$OUT/00_home.xml.txt" || fail "the launcher does not show the name Sacrifice"

# ---------- English ----------
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
clear_dialogs
adb exec-out screencap -p > "$OUT/01_main_en.png"
adb shell input swipe 3 900 680 900 250; sleep 3
dump_ui "$OUT/02_drawer_en.xml"; texts "$OUT/02_drawer_en.xml"
adb exec-out screencap -p > "$OUT/02_drawer_en.png"
grep -qE "^(Online|Live Chess) \|" "$OUT/02_drawer_en.xml.txt" || fail "our rows are not in the English drawer"
grep -qE "^ammar.chess \|" "$OUT/02_drawer_en.xml.txt" || fail "the English drawer header is not branded"
adb shell input keyevent 4; sleep 2
adb exec-out screencap -p > "$OUT/03_main_en_closed.png"
adb logcat -d | grep -E "ChessisDrawer" | tail -30 > "$OUT/log_en.txt"

# ---------- the language switch, both ways a person can do it ----------
adb shell "cmd locale set-app-locales $PKG --locales ar-EG" > "$OUT/locale.log" 2>&1
adb shell "settings put system system_locales ar-EG" >> "$OUT/locale.log" 2>&1
sleep 8
adb shell am force-stop "$PKG"; sleep 3
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 20
clear_dialogs
adb exec-out screencap -p > "$OUT/06_main_ar.png"
adb shell input swipe 3 900 680 900 250; sleep 4
dump_ui "$OUT/07_drawer_ar.xml"; texts "$OUT/07_drawer_ar.xml"
adb exec-out screencap -p > "$OUT/07_drawer_ar.png"
grep -q "الأونلاين" "$OUT/07_drawer_ar.xml.txt" || fail "our Arabic Online row is missing after the language switch"
grep -q "اللايف" "$OUT/07_drawer_ar.xml.txt" || fail "our Arabic Live row is missing after the language switch"
grep -qE "^حول \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic About row is still there"
grep -qE "^الملاحظات \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic Notes row is still there"
adb shell input keyevent 4; sleep 2
adb exec-out screencap -p > "$OUT/08_main_ar_closed.png"
adb logcat -d | grep -E "ChessisDrawer|AndroidRuntime|FATAL" | tail -60 > "$OUT/log_ar.txt"
adb logcat -d > "$OUT/log_full_ar.txt"
if grep -q 'FATAL EXCEPTION' "$OUT/log_full_ar.txt"; then fail "the app crashed during the language switch"; fi

for f in 00_home 01_main_en 02_drawer_en 03_main_en_closed 06_main_ar 07_drawer_ar 08_main_ar_closed; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: Sacrifice on the launcher, our drawer in English, our drawer in Arabic after the switch"
