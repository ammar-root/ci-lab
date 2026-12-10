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
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es preview 1 --es color light > "$OUT/launch.txt" 2>&1
cat "$OUT/launch.txt"
sleep 12
shot "g1"; texts "g1" >/dev/null
echo "=== screen: $(tr '\n' ' ' < "$OUT/g1_texts.txt" | cut -c1-160) ==="
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es remote '0'" > "$OUT/remote.txt" 2>&1
sleep 3
adb logcat -d -s WireSpike:V | grep -E "remote flag|e2.n.L" | tail -2
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es ask '1'" > "$OUT/ask.txt" 2>&1
sleep 2
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es moves 'e2e4'" > "$OUT/feed.txt" 2>&1
cat "$OUT/feed.txt"
echo "=== flag OFF: 24s watch for the engine answering for black ==="
for i in 1 2 3 4 5 6 7 8; do
  sleep 3
  shot "w$i"; texts "w$i" >/dev/null
  echo "--- w$i: $(grep -E '^[0-9]+\.|^[a-h][1-8]|^[A-Z]?[a-h]?[1-8]?x?[a-h][1-8]' "$OUT/w${i}_texts.txt" | head -8 | tr '\n' ' ')"
done
echo "=== spike log ==="
adb logcat -d -s WireSpike:V | grep -vE "beginning of" | tail -25
echo "=== crashes ==="
adb logcat -d | grep -E "FATAL|AndroidRuntime" | head -6
shot "final"; texts "final" >/dev/null
