#!/bin/bash
# final318: his own Online profile, opened directly by the lobby activity with the fixture flag.
# No onboarding walk, no board frames: this run only has to put the profile numbers on screen.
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

# his own profile, opened by the lobby itself: the activity takes the username and the fixture flag
adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" \
  --es fixture 1 --es profile hamouuth --es ammar.skin midnightfern > "$OUT/lobby_start.log" 2>&1
sleep 16; shot lobby; texts lobby

# if the overlay did not come up on its own, tap the avatar at the top left of the lobby
if ! grep -qaiE "Views|Friends|Joined" "$OUT/lobby_texts.txt"; then
  adb shell input tap 128 223; sleep 8
fi
shot profile; texts profile
adb shell input swipe 540 1800 540 1000 400; sleep 3
shot profile_scrolled; texts profile_scrolled

adb logcat -d > "$OUT/logcat_all.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
echo "--- profile frame text ---"
grep -aiE "1,?300|1300|2,?533|2533|1,?723|1723|1,?500|1500|16,?47|Joined|Friends|Views|hamouuth|Rapid|Blitz|Bullet" "$OUT/profile_texts.txt" | head -30
echo "--- profile LOG ---"
adb logcat -d | grep -aiE "profile|fixture|seed" | tail -20
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
echo "RUN OK"
