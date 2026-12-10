#!/bin/bash
# board36: after the app takes a wire move, watch whether its own bot replies.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
GAME=com.chessimprovement.chessis.online.OnlineGameActivity
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
texts() { uidump "$1"; python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:70],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }
tap_text() { python3 - "$OUT/$1.xml" "$2" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if not tx or tx.group(1).strip().upper()!=want.upper(): continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups()); print("%d %d"%((x1+x2)//2,(y1+y2)//2)); break
PY
}
clicks() { python3 - "$OUT/$1.xml" > "$OUT/$1_clicks.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    if 'clickable="true"' not in t: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    de=re.search(r'content-desc="([^"]*)"',t)
    tx=re.search(r' text="([^"]*)"',t)
    print("%4d %4d %4d %4d  %-24s %s" % (x1,y1,x2,y2,(tx.group(1)[:22] if tx else ''),
          (de.group(1)[:24] if de else '')))
PY
cat "$OUT/$1_clicks.txt"; }
result_gone() { grep -qi "You Won" "$OUT/$1_texts.txt" && return 1 || return 0; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1

# first run: the piece sheet comes back on every launch until it is answered, so answer it.
settle() {
  for i in $(seq 1 10); do
    uidump "s$i"
    if grep -q "Pick your board style" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 540 2237; sleep 4; continue
    fi
    if grep -q "New to chess" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 372 926; sleep 4; continue
    fi
    if grep -q "ACCEPT CHALLENGE\|Kanya wants" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 943 807; sleep 3; continue
    fi
    return 0
  done
}

adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 10
settle
adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
adb shell am start -n "$PKG/com.chessis.live.android.LiveActivity" > "$OUT/launch_live.txt" 2>&1
sleep 8
shot "live0"
texts live0
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus' | tr -d '\r')"
echo "=== declare a puzzle ==="
adb shell input tap 257 870
sleep 3
shot "puzzle"
echo "=== Start Live ==="
adb shell input tap 540 1648
sleep 9
shot "consent"
texts consent
echo "=== grant capture ==="
adb shell input tap 854 1582
sleep 14
shot "panel_a"
echo "--- services:"; adb shell dumpsys activity services "$PKG" 2>/dev/null | grep -aE "ServiceRecord" | head -5
echo "--- projection:"; adb shell dumpsys media_projection 2>/dev/null | head -6
echo "--- chessis log:"; adb logcat -d 2>/dev/null | grep -aiE "chessis(live|panel)" | tail -20
sleep 10
shot "panel_b"
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus' | tr -d '\r')"
echo "=== crashes ==="
adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -8
