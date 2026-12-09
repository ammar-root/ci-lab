#!/bin/bash
# board6: adds the Analysis Board screen per theme (eval bar + engine controls) - the drawer header with the brain mark, as he asked for it by name. (board style + CONTINUE, level, bot challenge X), then shoot.
# Board drawer-closed and drawer open, on a dark and a light theme.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
texts() { uidump "$1"; python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:80],'|',m.group(2))
PY
cat "$OUT/$1_texts.txt"; }
tap_re() {
  uidump tap_tmp
  local xy
  xy=$(python3 - "$OUT/tap_tmp.xml" "$1" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
pat=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t); d=re.search(r' content-desc="([^"]*)"',t)
    lab=((tx.group(1) if tx else '')+' '+(d.group(1) if d else '')).strip()
    if lab and re.search(pat,lab):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
print('NOMATCH'); sys.exit(3)
PY
)
  echo "tap_re $1 -> $xy"
  case "$xy" in NOMATCH*|"") return 1;; esac
  set -- $xy; adb shell input tap "$1" "$2"; return 0
}

tap_id() {
  uidump tap_id_tmp
  local xy
  xy=$(python3 - "$OUT/tap_id_tmp.xml" "$1" <<'PY2'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
want=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    rid=re.search(r'resource-id="([^"]*)"',t)
    if rid and rid.group(1).split('/')[-1]==want:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
print('NOMATCH'); sys.exit(3)
PY2
)
  echo "tap_id $1 -> $xy"
  case "$xy" in NOMATCH*|"") return 1;; esac
  set -- $xy; adb shell input tap "$1" "$2"; return 0
}

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c

# 1. the board with the drawer closed, on two themes, so the squares can be compared

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c

# First run, step by step: choose a board style AND press CONTINUE, pick a level, then close the bot
# challenge card by its own X. Only then is the board drawn and the drawer reachable.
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

for s in olive ios liquidglass; do
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin "$s" >/dev/null 2>&1
  sleep 20
  settle_first_run
  sleep 2
  adb shell input tap 960 1200; sleep 3
  shot "board_$s"
  adb shell input tap 96 2205; sleep 4
  shot "drawer_$s"; texts "drawer_$s" >/dev/null
  # the analysis board: eval bar and engine controls live there, not on the plain board screen
  adb shell input tap 960 1200; sleep 3
  adb shell input tap 96 2205; sleep 3
  tap_re "Analysis Board" || echo "no analysis row"
  sleep 8
  shot "analysis_$s"; texts "analysis_$s" >/dev/null
  tap_id ivPlayEngine || tap_id ivPlayLine || echo "no play id"
  sleep 6
  shot "analysis_run_$s"
  adb shell input tap 960 1200; sleep 2
done
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
echo "--- header mark lines ---"; grep -a "header mark\|header styled\|header overlay\|header view added" "$OUT/logcat_all.txt" | tail -6
echo "--- EVALBAR2 ---"; grep -a "EVALBAR2" "$OUT/logcat_all.txt" | tail -6
echo "--- ICONTINT2 ---"; grep -a "ICONTINT2" "$OUT/logcat_all.txt" | tail -8

echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
echo "RUN OK"
