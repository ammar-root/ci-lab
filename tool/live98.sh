#!/bin/bash
# live98: walk from launch to Settings, screenshotting every step.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>/dev/null; }
texts() { python3 - "$OUT/$1.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
out=[]
for m in re.finditer(r'<node[^>]*>',m0:=x):
    tag=m.group(0)
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    if not lab or not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    out.append('%s @%d,%d' % (lab[:40], (x1+x2)//2, (y1+y2)//2))
print(' | '.join(out[:24]))
PY
}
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
sleep 14
shot "00_launch"; dump "00_launch"
echo "00 texts: $(texts 00_launch)"
adb shell input tap 540 2240; sleep 4
shot "01_after_continue"; dump "01_after_continue"
echo "01 texts: $(texts 01_after_continue)"
echo "--- tap the fifth bottom tab (More)"
adb shell input tap 938 2068; sleep 5
shot "02_more_tab"; dump "02_more_tab"
echo "02 texts: $(texts 02_more_tab)"
echo "--- tap Settings if it is on this screen"
adb shell input tap 540 600; sleep 5
shot "03_after_tap"; dump "03_after_tap"
echo "03 texts: $(texts 03_after_tap)"
echo "--- clickable nodes now:"
python3 - "$OUT/03_after_tap.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    if 'clickable="true"' not in tag: continue
    t=re.search(r'text="([^"]*)"',tag); d=re.search(r'content-desc="([^"]*)"',tag)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',tag)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    lab=((t.group(1) if t else '')+' '+(d.group(1) if d else '')).strip()
    print('%d,%d %s' % ((x1+x2)//2,(y1+y2)//2, lab[:40]))
PY
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
