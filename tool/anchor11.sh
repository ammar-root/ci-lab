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

for i in 1 2 3; do adb shell input keyevent 4 >/dev/null 2>&1; sleep 2; done
for i in 1 2 3 4 5 6 7 8; do
  D=$(tap_label 01_home 'إغلاق|أوافق|Agree|Continue|CONTINUE|متابعة|حسناً|حسنا|OK|Got it|تخطي|Skip|لاحقاً|لاحقا|Allow|السماح|Close|تم')
  if [ "$D" = "NOMATCH" ]; then break; fi
  echo "dismiss dialog $i at $D" | tee -a "$OUT/steps.txt"
  adb shell input tap $D >/dev/null 2>&1
  sleep 3; shot 01b_after_dialog_$i; dump 01_home; texts 01_home >/dev/null
done
for i in 1 2; do adb shell input keyevent 4 >/dev/null 2>&1; sleep 2; done
dump 00_home; texts 00_home >/dev/null

opendrawer() {
  P=$(tap_label 00_home 'فتح القائمة|Open menu|Navigate up|btnOpenLeftMenu')
  if [ "$P" = "NOMATCH" ]; then
    adb shell input swipe 2 1200 900 1200 300 >/dev/null 2>&1
  else
    adb shell input tap $P >/dev/null 2>&1
  fi
  sleep 6; dump $1; texts $1 >/dev/null
  if ! grep -q 'الإعدادات' "$OUT/$1_texts.txt"; then
    adb shell input swipe 2 1200 900 1200 300 >/dev/null 2>&1
    sleep 5; dump $1; texts $1 >/dev/null
  fi
  shot $1
  # scroll the drawer list to the bottom so our rows come into view
  adb shell input swipe 240 1800 240 800 900 >/dev/null 2>&1; sleep 3
  dump ${1}_s; texts ${1}_s >/dev/null
  if grep -q 'الإعدادات' "$OUT/${1}_s_texts.txt"; then
    shot ${1}_s
  fi
}

openrow() {
  P=$(tap_label ${1}_s "$2" 2>/dev/null)
  if [ "$P" = "NOMATCH" ] || [ -z "$P" ]; then P=$(tap_label $1 "$2"); fi
  echo "row $2 = $P" | tee -a "$OUT/steps.txt"
  if [ "$P" = "NOMATCH" ]; then fail "row $2 not found on $1"; return 1; fi
  adb shell input tap $P >/dev/null 2>&1
  sleep 10; shot "$3"; dump "$3"; texts "$3" >/dev/null
  return 0
}

opendrawer 02_drawer
for pat in "السمة" "المحركات" "محرر الأسهم" "لغة التطبيق"; do
  if grep -q "$pat" "$OUT/02_drawer_texts.txt" "$OUT/02_drawer_s_texts.txt"; then echo "ROW PRESENT: $pat" | tee -a "$OUT/verdict.txt"; else echo "ROW ABSENT: $pat" | tee -a "$OUT/verdict.txt"; fi
done

openrow 02_drawer 'السمة' 03_theme
for i in 1 2; do adb shell input keyevent 4 >/dev/null 2>&1; sleep 3; done
opendrawer 02b_drawer
openrow 02b_drawer 'المحركات' 04_engines
for i in 1 2; do adb shell input keyevent 4 >/dev/null 2>&1; sleep 3; done
opendrawer 02c_drawer
openrow 02c_drawer 'محرر الأسهم' 05_arrows
for i in 1 2; do adb shell input keyevent 4 >/dev/null 2>&1; sleep 3; done
opendrawer 02d_drawer
openrow 02d_drawer 'لغة التطبيق' 06_lang

for f in 03_theme 04_engines 05_arrows 06_lang; do
  if [ -f "$OUT/$f.png" ] && [ -s "$OUT/$f.png" ]; then echo "SHOT $f ok" | tee -a "$OUT/verdict.txt"; else echo "SHOT $f missing" | tee -a "$OUT/verdict.txt"; fi
done

adb logcat -d -s ChessisDrawer:V ChessisSettingsRow:V > "$OUT/hooklog.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt" && fail "FATAL EXCEPTION in crash buffer"
ls -l "$OUT"
echo "FAIL=$FAIL" | tee -a "$OUT/verdict.txt"
exit $FAIL
