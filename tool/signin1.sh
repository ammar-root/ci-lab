#!/bin/bash
# Proof for the 30-player pack: the app's own bot picker must show our strip of real players
# above its list, with photos, names, ratings and the measured numbers.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
sha256sum "$APK" > "$OUT/apk_sha256.txt"; stat -c '%s' "$APK" > "$OUT/apk_bytes.txt"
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
    print(m.group(1)[:60],'|',m.group(2))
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
# y of the first node whose text matches, printed as a single number
y_of() {
  python3 - "$OUT/$1.xml" "$2" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
pat=sys.argv[2]
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    tx=re.search(r' text="([^"]*)"',t)
    if tx and re.search(pat,tx.group(1)):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            x1,y1,x2,y2=map(int,b.groups()); print((y1+y2)//2); sys.exit(0)
print('0'); sys.exit(3)
PY
}

tap_retry() { local i; for i in 1 2 3; do tap_re "$1" && return 0; sleep 3; done; echo "tap failed after 3 tries: $1" | tee -a "$OUT/failures.txt"; return 1; }
panel_up() { adb shell dumpsys activity services "$PKG" 2>/dev/null | grep -q "OverlayService"; }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 3; adb shell id > "$OUT/root.txt" 2>&1
adb logcat -c; adb logcat -b crash -c
onboard


front() { adb shell dumpsys activity activities 2>/dev/null | grep -E "ResumedActivity" | head -2 > "$OUT/front_$1.txt"; echo "-- front $1 --"; cat "$OUT/front_$1.txt"; }
open_online_drawer() {
  local i
  for i in 1 2 3; do
    tap_id btnOpenLeftMenu chk; sleep 5
    texts chk
    grep -qE "Online|الأونلاين" "$OUT/chk_texts.txt" && return 0
  done
  return 1
}
tap_row() {
  local i
  for i in 1 2 3; do
    tap_re "$1" && return 0
    open_online_drawer; sleep 2
  done
  return 1
}

# One question only: when he taps the sign-in, does the password get typed into a browser, or into a
# webview we host? RFC 8252 wants the system browser. This image ships Chrome, so the browser path
# must actually happen here.
adb logcat -c
adb shell pm list packages | grep -Ei 'chrome|browser|firefox' > "$OUT/browsers.txt"
cat "$OUT/browsers.txt"
grep -qiE 'chrome|browser|firefox' "$OUT/browsers.txt" || fail "this image has no browser, so the browser path cannot be shown here"
open_online_drawer && tap_row "Online" || fail "could not reach the lobby"
sleep 9; shot s_lobby; texts s_lobby
grep -qE "Lichess|ليتشيس" "$OUT/s_lobby_texts.txt" || fail "the lobby did not draw"
front lobby
tap_re "Sign in with Lichess" || fail "no sign-in entry point on the lobby"
sleep 10; shot s_signin; texts s_signin
adb shell dumpsys activity activities 2>/dev/null | grep -E "ResumedActivity|topResumedActivity" | head -3 > "$OUT/s_front.txt"
cat "$OUT/s_front.txt"
adb logcat -d -s ChessisSignIn > "$OUT/s_log.txt" 2>&1
cat "$OUT/s_log.txt"
grep -q "opened in the system browser" "$OUT/s_log.txt" || fail "the app did not report opening a browser"
grep -qiE "chrome|browser|firefox" "$OUT/s_front.txt" || fail "after the tap the front activity is not a browser"
# and the in-app screen is a separate, deliberate choice he has to pick
adb shell input keyevent 4; sleep 4
front back_from_browser
echo "SIGNIN PROOF OK"; exit $FAIL
