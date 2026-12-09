#!/bin/bash
# final320: the drawer on a dark and a light theme, after clearing first-run dialogs by their own X.
# Board frames too, drawer closed, so the squares can be compared across the two themes.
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

# close the first-run dialogs by their own X, whatever order they come in
clear_first_run() {
  for i in $(seq 1 8); do
    uidump fr
    xy=$(python3 - "$OUT/fr.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
blocked=re.search(r'What.s your level|Pick your board style|Kanya|challenge you',x)
if not blocked: print('CLEAR'); sys.exit(0)
best=None
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    d=re.search(r'content-desc="([^"]*)"',t)
    if d and re.search(r'[Cc]lose|[Dd]ismiss',d.group(1)):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
print('941 781'); sys.exit(0)
PY
)
    echo "first-run: $xy"
    case "$xy" in CLEAR) return 0;; esac
    set -- $xy; adb shell input tap "$1" "$2"; sleep 3
  done
  return 0
}

for s in midnightfern light; do
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" --es ammar.skin "$s" >/dev/null 2>&1
  sleep 24
  clear_first_run
  sleep 2; shot "board_$s"
  adb shell input tap 96 2205; sleep 4
  shot "drawer_$s"; texts "drawer_$s"
  clear_first_run
  adb shell input keyevent 4; sleep 2
done

adb logcat -d > "$OUT/logcat_all.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
echo "--- header mark lines ---"; grep -a "header mark\|header styled" "$OUT/logcat_all.txt" | tail -6
for f in board_midnightfern board_light drawer_midnightfern drawer_light; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- drawer rows seen ---"; grep -acE "Play|Themes|Settings" "$OUT/drawer_midnightfern_texts.txt"
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
echo "RUN OK"
