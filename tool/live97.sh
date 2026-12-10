#!/bin/bash
# live97: open Settings and tap every row, recording which ones respond.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>/dev/null; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do
  timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
  grep -q Success "$OUT/install.log" && break
  sleep 15
done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 12
shot "00_launch"; dump "00_launch"

findtap() { python3 - "$1" "$2" <<'PY'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='replace').read()
pat=re.compile(sys.argv[2],re.I)
for m in re.finditer(r'<node[^>]*>',xml):
    tag=m.group(0)
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    label=(t.group(1) if t else '')+' '+(d.group(1) if d else '')
    if pat.search(label):
        x1,y1,x2,y2=map(int,b.groups())
        print((x1+x2)//2,(y1+y2)//2, label.strip()[:40]); break
PY
}

echo "--- looking for a More / menu entry"
read MX MY ML <<< "$(findtap "$OUT/00_launch.xml" 'more|menu|settings|قائمة|المزيد')"
echo "hit: ${ML:-none} at ${MX:-?},${MY:-?}"
if [ -n "${MX:-}" ]; then adb shell input tap "$MX" "$MY"; sleep 5; shot "01_after_more"; dump "01_after_more"; fi

echo "--- looking for Settings"
read SX SY SL <<< "$(findtap "$OUT/01_after_more.xml" 'settings|الإعدادات')"
echo "hit: ${SL:-none} at ${SX:-?},${SY:-?}"
if [ -n "${SX:-}" ]; then adb shell input tap "$SX" "$SY"; sleep 5; fi
shot "02_settings"; dump "02_settings"

echo "--- clickable rows on this screen:"
python3 - "$OUT/02_settings.xml" > "$OUT/rows.txt" <<'PY'
import re,sys
xml=open(sys.argv[1],encoding='utf-8',errors='replace').read()
i=0
for m in re.finditer(r'<node[^>]*>',xml):
    tag=m.group(0)
    if 'clickable="true"' not in tag: continue
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    c=re.search(r'class="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    label=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    if x2-x1 < 60 or y2-y1 < 40: continue
    i+=1
    print(i, (x1+x2)//2, (y1+y2)//2, (c.group(1) if c else '-').split('.')[-1], label[:40])
PY
cat "$OUT/rows.txt"

n=0
while read -r idx x y cls label; do
  n=$((n+1))
  [ "$n" -gt 8 ] && break
  echo "--- tap row $idx ($label) at $x,$y"
  adb shell input tap "$x" "$y"; sleep 3
  shot "row_${idx}_after"; dump "row_${idx}_after"
  echo "row $idx label='$label' -> $(python3 - "$OUT/row_${idx}_after.xml" "$OUT/02_settings.xml" <<'PY'
import re,sys
def sig(p):
    x=open(p,encoding='utf-8',errors='replace').read()
    return ''.join(sorted(set(re.findall(r'text="([^"]+)"',x))))
a=sig(sys.argv[1]); b=sig(sys.argv[2])
print('changed' if a!=b else 'no-change')
PY
)"
  adb shell input keyevent 4; sleep 2
done < "$OUT/rows.txt"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
