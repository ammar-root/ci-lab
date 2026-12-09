#!/bin/bash
# final316: the Online profile screen for his account, so the seeded counters and the moving
# ratings can be read off the screen. Onboards, opens the drawer, opens Online, opens his profile,
# screenshots it twice (top and after a short scroll), and dumps the text of each frame.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell cmd overlay enable --user 0 com.android.internal.systemui.navbar.threebutton > /dev/null 2>&1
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
  uidump "id_$2"
  local id="$1" b
  b=$(grep -o "resource-id=\"$PKG:id/$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/id_$2.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped id $id"; return 0; fi
  echo "no id $id"; return 1
}
onboard() {
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25
  for step in 1 2 3 4 5 6 7 8; do
    tap_re "CONTINUE|Continue|NEXT|Next|START|SKIP|Skip|متابعة|تخطي" || adb shell input keyevent 66
    sleep 5
  done
  adb shell am force-stop "$PKG"; sleep 3
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb root > /dev/null 2>&1; sleep 3
adb logcat -c; adb logcat -b crash -c
onboard
shot home

# back to the board first: onboarding can leave the app on a bot challenge card
ensure_board() {
  local i
  for i in 1 2 3 4 5 6; do
    texts pre
    grep -q "Engine Paused" "$OUT/pre_texts.txt" && { echo "on the analysis board"; return 0; }
    tap_id ibBackArrow pre && { sleep 3; continue; }
    tap_re "ANALYZE A GAME INSTEAD|Analyze a game instead" && { sleep 4; continue; }
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
  done
  fail "could not reach the analysis board"; return 1
}
ensure_board

# the drawer, then Online
for i in 1 2 3 4; do
  texts chk
  grep -qE "^Online" "$OUT/chk_texts.txt" && break
  tap_id btnOpenLeftMenu chk; sleep 5
done
texts chk
tap_re "^Online" || fail "no Online row in the drawer"
sleep 10; shot online; texts online

# his own profile: the account name on the Online screen opens it
opened=0
for pat in "hamouuth" "ammar-cs" "Profile" "profile"; do
  if tap_re "$pat"; then opened=1; break; fi
done
[ "$opened" = "1" ] || fail "could not find a way into his own profile"
sleep 8; shot profile; texts profile
adb shell input swipe 540 1800 540 1100 400; sleep 3
shot profile_scrolled; texts profile_scrolled

adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -aE "PROFILE|ratingBase|moved" "$OUT/logcat_all.txt" | tail -20 > "$OUT/profile_log.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in home online profile profile_scrolled; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- what the profile frame says ---"
grep -aiE "1,?300|1300|19|2,?533|2533|1,?723|1723|1,?500|1500|Joined|Friends|Views|16,?47|hamouuth" "$OUT/profile_texts.txt" | head -30
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
[ "$FAIL" = "0" ] || { echo "RUN INVALID"; exit 1; }
echo "RUN OK"
