#!/bin/bash
# board27: the online game screen. The opponent row opens the profile, and a tapped piece stays visible.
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

settle_first_run() {
  for i in $(seq 1 12); do
    uidump fr
    act=$(python3 - "$OUT/fr.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
def node(labels):
    for m in re.finditer(r'<node[^>]*>',x):
        t=m.group(0)
        tx=re.search(r' text="([^"]*)"',t)
        lab=(tx.group(1) if tx else '').strip()
        for L in labels:
            if lab.lower()==L.lower():
                b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
                if b:
                    x1,y1,x2,y2=map(int,b.groups()); return "%d %d" % ((x1+x2)//2,(y1+y2)//2)
    return None
if 'Pick your board style' in x:
    a=node(['chessis']); b=node(['CONTINUE'])
    print('BOARD %s %s' % (a or 'NONE', b or 'NONE')); sys.exit(0)
if "level" in x and 'New to chess' in x:
    print('LEVEL %s' % (node(['New to chess']) or 'NONE')); sys.exit(0)
if 'Kanya wants to challenge' in x or 'ACCEPT CHALLENGE' in x:
    print('KANYA 943 807'); sys.exit(0)
if 'CONTINUE' in x:
    print('CONT %s' % (node(['CONTINUE']) or 'NONE')); sys.exit(0)
print('CLEAR')
PY
)
    echo "first-run: $act"
    case "$act" in CLEAR) return 0;; esac
    kind=${act%% *}; rest=${act#* }
    case "$kind" in
      BOARD) set -- $rest; [ "$1" = NONE ] || adb shell input tap "$1" "$2"; sleep 2
             [ "$3" = NONE ] || adb shell input tap "$3" "$4"; sleep 4;;
      LEVEL|CONT) set -- $rest; [ "$1" = NONE ] || adb shell input tap "$1" "$2"; sleep 4;;
      KANYA) set -- $rest; adb shell input tap "$1" "$2"; sleep 3;;
    esac
  done
  return 0
}


descbox() { python3 - "$OUT/$1.xml" "$2" <<'PY2'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    de=re.search(r'content-desc="([^"]*)"',t)
    if not de or de.group(1).strip()!=want: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    print("%d %d %d %d" % (x1,y1,x2,y2)); break
PY2
}

adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
adb shell input keyevent 3; sleep 3
adb shell am start -n "$PKG/$GAME" --es preview 1 --es color dark >/dev/null 2>&1
sleep 12
shot "g0"; texts "g0" >/dev/null
BOARD=$(descbox g0 board); echo "board bounds: [$BOARD]"

# the opponent row opens the profile
OPP=$(descbox g0 opponent); echo "opponent row: [$OPP]"
if [ -n "$OPP" ]; then
  set -- $OPP
  adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); sleep 3
  shot "p1"; texts "p1"
  CLOSE=$(descbox p1 "close profile")
  if [ -n "$CLOSE" ]; then
    set -- $CLOSE
    adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); sleep 2
  fi
  shot "p2"
fi

# a tapped piece: e2 and e7, computed from the board's own bounds
if [ -n "$BOARD" ]; then
  TAPS=$(python3 - "$BOARD" <<'PY2'
import sys
x1,y1,x2,y2 = map(int, sys.argv[1].split())
s = min(x2-x1, y2-y1) / 8.0
for name, col, row in (("e2",4,6), ("e7",4,1)):
    print("%s %d %d" % (name, int(x1 + (col+0.5)*s), int(y1 + (row+0.5)*s)))
PY2
)
  echo "taps: $TAPS"
  for t in $TAPS; do :; done
  E2X=$(echo "$TAPS" | awk '/^e2/{print $2}'); E2Y=$(echo "$TAPS" | awk '/^e2/{print $3}')
  E7X=$(echo "$TAPS" | awk '/^e7/{print $2}'); E7Y=$(echo "$TAPS" | awk '/^e7/{print $3}')
  adb shell input tap "$E2X" "$E2Y"; sleep 2; shot "s1"; texts "s1" >/dev/null
  adb shell input tap "$E7X" "$E7Y"; sleep 2; shot "s2"; texts "s2" >/dev/null
  adb shell input tap "$E2X" "$E2Y"; sleep 2; shot "s3"
fi

echo "=== log ==="
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -c "profile: sheet opened" "$OUT/logcat_all.txt" | sed 's/^/profile sheets opened: /'
grep -E "profile: (could not|sheet)" "$OUT/logcat_all.txt" | tail -3
grep -E "FATAL|AndroidRuntime" "$OUT/logcat_all.txt" | head -5
