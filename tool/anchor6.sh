#!/bin/bash
# Proves our Settings rows render on an Arabic device: installs the APK, sets the phone to
# Arabic, opens the drawer and Settings, dumps and screenshots, then taps the language row.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=com.chessimprovement.chessis
APK=${APK:-/tmp/Chessis-anchor.apk}
FAIL=0
fail() { echo "FATAL: $*" | tee -a "$OUT/fatal.txt"; FAIL=1; }

if [ ! -f "$APK" ]; then
  TOK=$(git -C priv config --get remote.origin.url 2>/dev/null | sed -E 's|.*x-access-token:([^@]+)@.*|\1|')
  REL=$(curl -sSL -H "Authorization: Bearer $TOK" "https://api.github.com/repos/${SRC_REPO:-ammar-root/chessis-build}/releases/tags/anchor-test")
  AID=$(echo "$REL" | python3 -c "import sys,json;d=json.load(sys.stdin);print([a['id'] for a in d.get('assets',[]) if a['name'].endswith('.apk')][0])")
  curl -sSL -H "Authorization: Bearer $TOK" -H "Accept: application/octet-stream" \
    "https://api.github.com/repos/${SRC_REPO:-ammar-root/chessis-build}/releases/assets/$AID" -o "$APK"
fi
echo "apk: $(ls -l "$APK" 2>&1)"
sha256sum "$APK" > "$OUT/apk_sha256.txt" 2>&1; ls -l "$APK" >> "$OUT/apk_sha256.txt" 2>&1
cat "$OUT/apk_sha256.txt"
adb shell getprop ro.build.version.sdk > "$OUT/sdk.txt" 2>&1; cat "$OUT/sdk.txt"

adb root > "$OUT/locale.txt" 2>&1 || true
sleep 5
adb shell "setprop persist.sys.locale ar-EG" >> "$OUT/locale.txt" 2>&1
adb shell "getprop persist.sys.locale" >> "$OUT/locale.txt" 2>&1
adb reboot
adb wait-for-device
for i in $(seq 1 90); do
  B=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
  [ "$B" = "1" ] && break
  sleep 5
done
adb shell getprop persist.sys.locale >> "$OUT/locale.txt" 2>&1
adb shell settings get system system_locales >> "$OUT/locale.txt" 2>&1
cat "$OUT/locale.txt"

shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$OUT/$1.xml" >/dev/null 2>&1; }
texts() {
python3 - "$OUT/$1.xml" "$OUT/$1_texts.txt" <<'PY'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
rows = []
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    t = re.search(r'text="([^"]*)"', tag); d = re.search(r'content-desc="([^"]*)"', tag)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    cls = re.search(r'class="([^"]*)"', tag)
    label = (t.group(1) if t else '') + '|' + (d.group(1) if d else '')
    if label.strip('|') and b:
        rows.append((label, tuple(map(int, b.groups())), cls.group(1) if cls else ''))
with open(sys.argv[2], 'w') as f:
    for label, b, cls in rows:
        f.write('%s %s %s\n' % (label, b, cls))
print(open(sys.argv[2]).read())
PY
}
tap_label() {
python3 - "$OUT/$1.xml" "$2" <<'PY'
import re, sys
xml = open(sys.argv[1], encoding='utf-8', errors='ignore').read()
pat = sys.argv[2]
best = None
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    t = re.search(r'text="([^"]*)"', tag); d = re.search(r'content-desc="([^"]*)"', tag)
    label = (t.group(1) if t else '') + ' ' + (d.group(1) if d else '')
    if re.search(pat, label, re.I):
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if b:
            x1, y1, x2, y2 = map(int, b.groups()); best = ((x1+x2)//2, (y1+y2)//2); break
if best is None:
    print('NOMATCH'); sys.exit(3)
print('%d %d' % best)
PY
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; IE=$?
echo "install_exit=$IE" >> "$OUT/install.log"; cat "$OUT/install.log"
[ $IE -ne 0 ] && fail "install failed"
adb shell pm path "$PKG" > "$OUT/pm_path.txt" 2>&1
grep -q 'package:' "$OUT/pm_path.txt" || fail "package not installed"

adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.log" 2>&1
sleep 40; shot 01_home; dump 01_home; texts 01_home >/dev/null
adb shell ps -A | grep -i chessis > "$OUT/ps.txt" 2>&1
grep -q chessis "$OUT/ps.txt" || fail "app process not running"

# dismiss any first-run dialog that would sit on top of the drawer button
for i in 1 2 3 4 5 6 7 8; do
  D=$(tap_label 01_home 'إغلاق|أوافق|Agree|Continue|CONTINUE|متابعة|حسناً|حسنا|OK|Got it|تخطي|Skip|لاحقاً|لاحقا|Allow|السماح|Close|تم')
  if [ "$D" = "NOMATCH" ]; then break; fi
  echo "dismiss dialog $i at $D" | tee -a "$OUT/steps.txt"
  adb shell input tap $D >/dev/null 2>&1
  sleep 3; shot 01b_after_dialog_$i; dump 01_home; texts 01_home >/dev/null
done

POS=$(tap_label 01_home 'btnOpenLeftMenu|Open menu|Navigate up|فتح القائمة')
if [ "$POS" = "NOMATCH" ]; then
  adb shell input swipe 2 1200 900 1200 300 >/dev/null 2>&1
else
  adb shell input tap $POS >/dev/null 2>&1
fi
sleep 6; shot 02_drawer; dump 02_drawer; texts 02_drawer >/dev/null

POS=$(tap_label 02_drawer 'الإعدادات|Settings')
echo "settings_row=$POS" | tee -a "$OUT/steps.txt"
if [ "$POS" = "NOMATCH" ]; then fail "no Settings row in the drawer dump"; else adb shell input tap $POS >/dev/null 2>&1; fi
sleep 10; shot 03_settings; dump 03_settings; texts 03_settings >/dev/null

for pat in "لغة التطبيق" "App language" "المحركات" "Engines" "السمة العامة" "General theme" "شكل سهم التلميح" "Hint arrow shape"; do
  if grep -q "$pat" "$OUT/03_settings_texts.txt"; then echo "PRESENT: $pat" | tee -a "$OUT/verdict.txt"; else echo "ABSENT: $pat" | tee -a "$OUT/verdict.txt"; fi
done

POS=$(tap_label 03_settings 'لغة التطبيق|App language')
echo "language_row=$POS" | tee -a "$OUT/steps.txt"
if [ "$POS" != "NOMATCH" ]; then
  adb shell input tap $POS >/dev/null 2>&1; sleep 4; shot 04_lang_dialog; dump 04_lang_dialog; texts 04_lang_dialog >/dev/null
fi

# the anchor preference lives inside the "Board & pieces" group, so go one level deeper
POS=$(tap_label 03_settings 'الرقعة والقطع|Board & pieces')
echo "board_group=$POS" | tee -a "$OUT/steps.txt"
if [ "$POS" != "NOMATCH" ]; then
  adb shell input tap $POS >/dev/null 2>&1
  sleep 8; shot 04_board; dump 04_board; texts 04_board >/dev/null
  adb shell input swipe 540 1900 540 900 400 >/dev/null 2>&1; sleep 3; shot 04b_board_scrolled; dump 04b_board; texts 04b_board >/dev/null
  for pat in "لغة التطبيق" "App language" "المحركات" "Engines" "السمة العامة" "General theme" "شكل سهم التلميح" "Hint arrow shape"; do
    if grep -q "$pat" "$OUT/04_board_texts.txt"; then echo "DEEP PRESENT: $pat" | tee -a "$OUT/verdict.txt"; else echo "DEEP ABSENT: $pat" | tee -a "$OUT/verdict.txt"; fi
  done
  POS2=$(tap_label 04_board 'لغة التطبيق|App language')
  echo "deep_language_row=$POS2" | tee -a "$OUT/steps.txt"
  if [ "$POS2" != "NOMATCH" ]; then
    adb shell input tap $POS2 >/dev/null 2>&1; sleep 4; shot 05_lang_dialog; dump 05_lang_dialog; texts 05_lang_dialog >/dev/null
  fi
fi

adb logcat -d -s ChessisDrawer:V ChessisSettingsRow:V > "$OUT/hooklog.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt" && fail "FATAL EXCEPTION in crash buffer"
ls -l "$OUT"
echo "FAIL=$FAIL" | tee -a "$OUT/verdict.txt"
exit $FAIL
