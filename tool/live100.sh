#!/bin/bash
# live100: clear every first-run sheet, then walk to Settings and tap its rows.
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
    out.append('%s @%d,%d' % (lab[:30], (x1+x2)//2, (y1+y2)//2))
print(' | '.join(out[:16]))
PY
}
findxy() { python3 - "$OUT/$1.xml" "$2" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
pat=re.compile(sys.argv[2],re.I)
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    if pat.search(lab):
        x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); break
PY
}
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
for step in 1 2 3 4 5; do
  dump "s$step"
  echo "s$step: $(texts s$step)"
  read CX CY < <(findxy "s$step" '^continue$')
  if [ -n "${CX:-}" ]; then echo "s$step tap CONTINUE $CX,$CY"; adb shell input tap "$CX" "$CY"; sleep 4; continue; fi
  read LX LY < <(findxy "s$step" 'new to chess')
  if [ -n "${LX:-}" ]; then echo "s$step tap level $LX,$LY"; adb shell input tap "$LX" "$LY"; sleep 5; continue; fi
  read XX XY < <(findxy "s$step" '^close$')
  if [ -n "${XX:-}" ]; then echo "s$step tap Close $XX,$XY"; adb shell input tap "$XX" "$XY"; sleep 4; continue; fi
  echo "s$step nothing to dismiss"; break
done
shot "10_home"; dump "10_home"
echo "10: $(texts 10_home)"
echo "--- fifth bottom tab"
adb shell input tap 938 2068; sleep 5
shot "11_tab5"; dump "11_tab5"
echo "11: $(texts 11_tab5)"
read SX SY < <(findxy "11_tab5" 'settings')
if [ -n "${SX:-}" ]; then echo "tap Settings $SX,$SY"; adb shell input tap "$SX" "$SY"; sleep 5; else echo "no Settings label"; fi
shot "12_settings"; dump "12_settings"
echo "12: $(texts 12_settings)"
python3 - "$OUT/12_settings.xml" > "$OUT/rows.txt" <<'PY'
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
    i+=1; print(i,(x1+x2)//2,(y1+y2)//2,lab[:30])
PY
cat "$OUT/rows.txt"
echo "--- tapping the first three rows"
n=0
while read -r idx x y lab; do
  n=$((n+1)); [ "$n" -gt 3 ] && break
  echo "tap $idx '$lab' at $x,$y"; adb shell input tap "$x" "$y"; sleep 3
  shot "row$idx"; dump "row$idx"
  echo "row$idx: $(texts row$idx | cut -c1-200)"
  adb shell input keyevent 4; sleep 2
done < "$OUT/rows.txt"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
