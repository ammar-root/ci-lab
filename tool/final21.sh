#!/bin/bash
# The first launch of this app shows its own "Pick your board style" dialog, and that is what ate
# the last two runs' taps. Dismiss it first, then: main screen, drawer, the offline game screen,
# the bot picker, and the same screens again with Arabic as the app's language.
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
tap_text() {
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
# the app's own first-run dialog, in either language
dismiss_onboarding() {
  dump_ui "$OUT/_onboard.xml"; texts "$OUT/_onboard.xml"
  tap_text "$OUT/_onboard.xml" '^(CONTINUE|متابعة)$' && { sleep 3; return 0; }
  return 1
}
open_drawer() { adb shell input swipe 3 900 680 900 250; sleep 3; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1

# ---------- English ----------
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 18
dismiss_onboarding && sleep 2
dump_ui "$OUT/01_main_en.xml"; texts "$OUT/01_main_en.xml"
adb exec-out screencap -p > "$OUT/01_main_en.png"
open_drawer
dump_ui "$OUT/02_drawer_en.xml"; texts "$OUT/02_drawer_en.xml"
adb exec-out screencap -p > "$OUT/02_drawer_en.png"
grep -qE "^(Online|Live Chess) \|" "$OUT/02_drawer_en.xml.txt" || fail "our rows are not in the English drawer"
grep -qE "^ammar.chess \|" "$OUT/02_drawer_en.xml.txt" || fail "the English drawer header is not branded"
tap_text "$OUT/02_drawer_en.xml" '^Play chess$' && { sleep 12; dump_ui "$OUT/10_offline.xml"; texts "$OUT/10_offline.xml"; adb exec-out screencap -p > "$OUT/10_offline.png"; }
tap_text "$OUT/10_offline.xml" '^(Layla|Diego|Aino|Leni|Nikos|Teo)$' && { sleep 5; dump_ui "$OUT/11_picker.xml"; texts "$OUT/11_picker.xml"; adb exec-out screencap -p > "$OUT/11_picker.png"; }
adb logcat -d | grep -E "ChessisDrawer|ChessisPlayers" | tail -40 > "$OUT/log_en.txt"

# ---------- Arabic ----------
adb shell input keyevent 4; sleep 2
adb shell "cmd locale set-app-locales $PKG --locales ar-EG" > "$OUT/locale.log" 2>&1
adb shell "cmd locale get-app-locales $PKG" >> "$OUT/locale.log" 2>&1
adb shell am force-stop "$PKG"; sleep 3
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 20
dismiss_onboarding && sleep 2
adb exec-out screencap -p > "$OUT/06_main_ar.png"
open_drawer
dump_ui "$OUT/07_drawer_ar.xml"; texts "$OUT/07_drawer_ar.xml"
adb exec-out screencap -p > "$OUT/07_drawer_ar.png"
grep -q "الأونلاين" "$OUT/07_drawer_ar.xml.txt" || fail "our Arabic Online row is missing after the language switch"
grep -q "اللايف" "$OUT/07_drawer_ar.xml.txt" || fail "our Arabic Live row is missing after the language switch"
grep -qE "^حول \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic About row is still there"
grep -qE "^الملاحظات \|" "$OUT/07_drawer_ar.xml.txt" && fail "the stock Arabic Notes row is still there"
adb logcat -d | grep -E "ChessisDrawer|AndroidRuntime|FATAL" | tail -60 > "$OUT/log_ar.txt"
if grep -q 'FATAL EXCEPTION' "$OUT/log_ar.txt"; then fail "the app crashed during the language switch"; fi

for f in 01_main_en 02_drawer_en 06_main_ar 07_drawer_ar; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
[ "$FAIL" = "0" ] || { echo "--- failures ---"; cat "$OUT/failures.txt"; exit 1; }
echo "RUN OK: drawer ours in English and in Arabic after the language switch"
