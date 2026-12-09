#!/bin/bash
# board8: the Online screen (Lichess) with report and block in the player profile menu.
# Opens the lobby, opens a real player's profile, opens the profile menu, taps Block.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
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
# tap a labelled node by its exact text
tap_text() { python3 - "$OUT/$1.xml" "$2" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if not tx or tx.group(1)!=want: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups()); print("%d %d"%((x1+x2)//2,(y1+y2)//2)); break
PY
}
# the top-right clickable node: the profile's three-dot menu
tap_more() { python3 - "$OUT/$1.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
w=0
m=re.search(r'bounds="\[0,0\]\[(\d+),(\d+)\]"',x)
if m: w=int(m.group(1))
best=None
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    if 'clickable="true"' not in t: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if y2 > 420 or x1 < (w or 1080)*0.72: continue
    if best is None or x1 > best[0]: best=(x1,y1,x2,y2)
print("%d %d"%((best[0]+best[2])//2,(best[1]+best[3])//2) if best else "NONE")
PY
}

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

adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 20
settle_first_run
sleep 2
adb shell input tap 960 1200; sleep 3
adb shell input tap 96 2205; sleep 4
# the Online row: second from the bottom of the drawer
adb shell input tap 367 1998; sleep 10
shot "online"; texts "online" >/dev/null

# a real player's profile, opened straight from the lobby's own extra
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" --es profile thibault >/dev/null 2>&1
sleep 12
shot "profile"; texts "profile" >/dev/null
MORE=$(tap_more profile)
echo "profile menu button: $MORE"
if [ "$MORE" != "NONE" ]; then
  adb shell input tap $MORE; sleep 3
  shot "menu"; texts "menu"
  BLOCK=$(tap_text menu "Block player")
  echo "block row: ${BLOCK:-NONE}"
  if [ -n "${BLOCK:-}" ]; then
    adb shell input tap $BLOCK; sleep 4
    shot "block"; texts "block"
  fi
fi
echo "=== logcat report/block ==="
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -i "ChessisOnlineLobby" "$OUT/logcat_all.txt" | grep -i "report\|relation" | tail -20
