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


# First run: pick NOTHING. The app's own board is whatever it draws with no board style chosen,
# which is what the reference frame has to show. Only CONTINUE / level / Kanya are tapped.
settle_first_run() {
  for i in $(seq 1 12); do
    uidump "fr$i"
    act=$(python3 - "$OUT/fr$i.xml" <<'PY'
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
    print('BOARD %s' % (node(['CONTINUE']) or 'NONE')); sys.exit(0)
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
      BOARD) echo "--- board style screen, untouched:"; cat "$OUT/fr${i}_texts.txt"
             set -- $rest; [ "$1" = NONE ] || adb shell input tap "$1" "$2"; sleep 4;;
      LEVEL|CONT) set -- $rest; [ "$1" = NONE ] || adb shell input tap "$1" "$2"; sleep 4;;
      KANYA) set -- $rest; adb shell input tap "$1" "$2"; sleep 3;;
    esac
  done
  return 0
}

shot() { adb exec-out screencap -p > "$OUT/$1.png"; }

adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
adb shell input keyevent 3; sleep 3
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 10
settle_first_run
for i in $(seq 1 12); do
  uidump "eng$i"
  grep -q "strongest chess engine" "$OUT/eng${i}_texts.txt" 2>/dev/null || break
  sleep 5
done
adb logcat -c

LOBBY=com.chessimprovement.chessis.online.OnlineLobbyActivity
adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
adb shell am start -n "$PKG/$LOBBY" > "$OUT/launch_lobby.txt" 2>&1
sleep 9
texts lobby
# tap the lobby header card -> app's own Profile screen
T=$(tap_text lobby "Sign in with Lichess")
set -- $T
echo "lobby tap: $T"
if [ -n "${1:-}" ]; then adb shell input tap "$1" "$2"; fi
sleep 7
shot "profile"
texts profile
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
# on the Profile screen, tap the LAST "Sign in with Lichess" node (the blue button, not the header card)
T2=$(python3 - "$OUT/profile.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
best=None
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if not tx or tx.group(1).strip().lower()!='sign in with lichess': continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if not b: continue
    x1,y1,x2,y2=map(int,b.groups())
    if best is None or y1>best[1]: best=((x1+x2)//2,(y1+y2)//2,y1)
print("%d %d"%(best[0],best[1]) if best else "")
PY
)
set -- $T2
echo "profile button tap: $T2"
if [ -n "${1:-}" ]; then adb shell input tap "$1" "$2"; fi
sleep 6
shot "chrome1"
texts chrome1
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
T3=$(tap_text chrome1 "Use without an account")
set -- $T3
echo "dismiss tap: $T3"
if [ -n "${1:-}" ]; then adb shell input tap "$1" "$2"; fi
sleep 15
shot "lichess1"
texts lichess1
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
sleep 15
shot "lichess2"
texts lichess2
echo "--- focus: $(adb shell dumpsys window 2>/dev/null | grep -m1 -E 'mCurrentFocus|mFocusedApp' | tr -d '\r')"
echo "=== crashes ==="
adb logcat -d 2>/dev/null | grep -aE "FATAL|AndroidRuntime" | head -6
