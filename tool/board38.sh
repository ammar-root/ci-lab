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



step() { python3 - "$OUT/$1.xml" <<'PY2'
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
if 'ammar.chess' in x and 'Play Chess' in x:
    print('DRAWER'); sys.exit(0)
if 'Pick your board style' in x:
    print('TAP %s' % (node(['CONTINUE']) or '1000 1000')); sys.exit(0)
if 'New to chess' in x:
    print('TAP %s' % (node(['New to chess']) or '1000 1000')); sys.exit(0)
if 'ACCEPT CHALLENGE' in x:
    print('TAP %s' % (node(['ACCEPT CHALLENGE']) or '1000 1000')); sys.exit(0)
if 'CONTINUE' in x:
    print('TAP %s' % (node(['CONTINUE']) or '1000 1000')); sys.exit(0)
if 'Play Chess' in x and 'Analysis Board' in x:
    print('TAP %s' % (node(['Play Chess']) or '1000 1000')); sys.exit(0)
print('UNKNOWN')
PY2
}

adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
adb shell input keyevent 3; sleep 3
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 10
for i in $(seq 1 16); do
  uidump "st$i"
  A=$(step "st$i"); echo "step $i: $A  | $(tr '\n' ' ' < "$OUT/st${i}_texts.txt" | cut -c1-120)"
  case "$A" in
    UNKNOWN) break;;
    DRAWER) adb shell input tap 1000 1000; sleep 3;;
    TAP*) set -- ${A#TAP }; adb shell input tap "$1" "$2"; sleep 5
          uidump "chk$i"; A2=$(step "chk$i")
          echo "   after tap: $A2"
          case "$A2" in UNKNOWN) break;; esac;;
  esac
done
echo "=== resumed: $(adb shell dumpsys activity activities | grep -m1 mResumedActivity) ==="
shot "g2"; texts "g2" >/dev/null
cat "$OUT/g2_texts.txt"

# if the challenge card is still up, take it once and let the game settle
if grep -q "ACCEPT CHALLENGE" "$OUT/g2_texts.txt"; then
  adb shell input tap 539 1481; sleep 6
  shot "g3"; texts "g3" >/dev/null; cat "$OUT/g3_texts.txt"
fi
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es remote '1'" > "$OUT/remote.txt" 2>&1
cat "$OUT/remote.txt"
sleep 5
echo "=== flag log ==="; adb logcat -d -s WireSpike:V | grep -E "remote flag|e2.n.L" | tail -3
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es moves 'e2e4'" > "$OUT/feed1.txt" 2>&1
cat "$OUT/feed1.txt"
echo "=== watching 24s for any engine reply after our side moved ==="
for i in 1 2 3 4 5 6 7 8; do
  sleep 3
  shot "w$i"; texts "w$i" >/dev/null
  echo "--- w$i: $(grep -E '^[0-9]+\.|^[a-h][1-8]|^[A-Z]?[a-h]?[1-8]?x?[a-h][1-8]' "$OUT/w${i}_texts.txt" | head -8 | tr '\n' ' ')"
done
echo "=== opponent move arrives from outside ==="
adb shell "am broadcast -a com.chessimprovement.chessis.WIRE_SPIKE --es moves 'e7e5'" > "$OUT/feed2.txt" 2>&1
cat "$OUT/feed2.txt"
for i in 1 2 3 4; do
  sleep 3
  shot "x$i"; texts "x$i" >/dev/null
  echo "--- x$i: $(grep -E '^[0-9]+\.|^[a-h][1-8]|^[A-Z]?[a-h]?[1-8]?x?[a-h][1-8]' "$OUT/x${i}_texts.txt" | head -8 | tr '\n' ' ')"
done
echo "=== spike log ==="
adb logcat -d -s WireSpike:V | grep -vE "beginning of" | tail -30
echo "=== engine words in log ==="
adb logcat -d | grep -iE "stockfish|bestmove|engine" | tail -8
echo "=== crashes ==="
adb logcat -d | grep -E "FATAL|AndroidRuntime" | head -8
shot "final"; texts "final" >/dev/null
