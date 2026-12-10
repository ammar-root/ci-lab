#!/bin/bash
# live99: clear the two first-run sheets, reach Settings, tap every row.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>/dev/null; }
texts() { python3 - "$OUT/$1.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
out=[]
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    if not lab or not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    out.append('%s @%d,%d' % (lab[:34], (x1+x2)//2, (y1+y2)//2))
print(' | '.join(out[:20]))
PY
}
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
echo "--- board style sheet: CONTINUE"
adb shell input tap 540 2240; sleep 4
shot "01_after_board"; dump "01_after_board"
echo "01: $(texts 01_after_board)"
echo "--- level sheet: New to chess"
adb shell input tap 372 926; sleep 6
shot "02_home"; dump "02_home"
echo "02: $(texts 02_home)"
echo "--- fifth bottom tab"
adb shell input tap 938 2068; sleep 5
shot "03_tab5"; dump "03_tab5"
echo "03: $(texts 03_tab5)"
echo "--- open Settings if named on screen"
python3 - "$OUT/03_tab5.xml" > "$OUT/setpos.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    if re.search(r'settings',lab,re.I):
        x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PY
if [ -s "$OUT/setpos.txt" ]; then read SX SY < "$OUT/setpos.txt"; echo "settings at $SX,$SY"; adb shell input tap "$SX" "$SY"; sleep 5; else echo "no settings label on this screen"; fi
shot "04_settings"; dump "04_settings"
echo "04: $(texts 04_settings)"
echo "--- clickable rows:"
python3 - "$OUT/04_settings.xml" > "$OUT/rows.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
i=0
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    if 'clickable="true"' not in tag: continue
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if y2-y1 < 60: continue
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    i+=1; print(i,(x1+x2)//2,(y1+y2)//2,lab[:34])
PY
cat "$OUT/rows.txt"
n=0
while read -r idx x y lab; do
  n=$((n+1)); [ "$n" -gt 7 ] && break
  echo "--- tap row $idx '$lab'"
  adb shell input tap "$x" "$y"; sleep 3
  shot "row_${idx}"; dump "row_${idx}"
  echo "row $idx now: $(texts row_${idx} | cut -c1-220)"
  adb shell input keyevent 4; sleep 2
done < "$OUT/rows.txt"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
