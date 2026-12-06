#!/bin/bash
# Sign-in proof: the lobby opens, the WebView renders lichess.org, a new throwaway account is made
# on Lichess's own page, the redirect comes back, the token is exchanged, and the lobby shows the
# account. Nothing here prints the password: it is generated in memory and typed straight in.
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
    print(m.group(1)[:70],'|',m.group(2))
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
# prints "x y" of the n-th EditText-ish node on screen (1-based), or NOMATCH
field_xy() {
  uidump fields
  python3 - "$OUT/fields.xml" "$1" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
n=int(sys.argv[2]); seen=0
for m in re.finditer(r'<node[^>]*>',x):
    t=m.group(0)
    c=re.search(r'class="([^"]*)"',t)
    if c and ('EditText' in c.group(1) or 'TextField' in c.group(1)):
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
        if b:
            seen+=1
            if seen==n:
                x1,y1,x2,y2=map(int,b.groups()); print((x1+x2)//2,(y1+y2)//2); sys.exit(0)
print('NOMATCH'); sys.exit(3)
PY
}
type_into() { # $1 = 1-based field index, $2 = text (never traced for secrets: caller turns xtrace off)
  local xy
  xy=$(field_xy "$1")
  echo "field $1 -> $xy"
  case "$xy" in NOMATCH*|"") return 1;; esac
  set -- $xy
  adb shell input tap "$1" "$2"; sleep 1
  adb shell input text "$3"
  return 0
}
fill_form() {
  set +x
  type_into 1 "$USER" || true
  type_into 2 "$PW" || true
  if [ "$(field_xy 3)" != "NOMATCH" ]; then type_into 3 "$EMAIL" || true; fi
  set -x
}
resumed() { adb shell dumpsys activity activities 2>/dev/null | grep -E "mResumedActivity|topResumedActivity" | head -2; }

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 3
adb logcat -c; adb logcat -b crash -c
onboard

ensure_board() {
  local i
  for i in 1 2 3 4 5; do
    texts pre
    grep -q "Engine Paused" "$OUT/pre_texts.txt" && return 0
    tap_id ibBackArrow pre && { sleep 3; continue; }
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
  done
  fail "could not reach the analysis board"; return 1
}
open_drawer() {
  local i
  for i in 1 2 3; do
    texts chk
    grep -q "Games Archive" "$OUT/chk_texts.txt" && return 0
    tap_id btnOpenLeftMenu chk; sleep 5
  done
  fail "the drawer would not open"; return 1
}

# 1. the lobby, in its dark form
ensure_board
open_drawer
tap_re "Online" || fail "no Online row in the drawer"
sleep 7; shot lobby; texts lobby
resumed > "$OUT/resumed_lobby.txt"
grep -qi "lichess" "$OUT/lobby_texts.txt" || fail "the lobby did not open"

# 2. into the WebView
tap_re "(?i)sign in with lichess" || fail "no sign-in button on the lobby"
sleep 12; shot web1; texts web1
resumed > "$OUT/resumed_web1.txt"
grep -q "SignInActivity\|LichessSignIn" "$OUT/resumed_web1.txt" || echo "note: not on the sign-in activity"

# 3. walk the Lichess pages: register, fill, submit, authorize. One action per step.
PW=$(head -c 64 /dev/urandom | tr -dc 'A-Za-z0-9' | head -c 20)
USER="ammarchess-test-$(( (RANDOM % 9000) + 1000 ))"
echo "username: $USER"
EMAIL="ammarchess-test-$(( (RANDOM % 9000) + 1000 ))@example.invalid"
echo "email: $EMAIL"
for step in 1 2 3 4 5 6 7 8 9 10 11 12; do
  texts "w$step"
  if grep -qi "signed in as" "$OUT/w${step}_texts.txt"; then echo "lobby reports signed in at step $step"; break; fi
  if grep -qi "captcha\|not a robot\|verify you are human\|hcaptcha\|cloudflare\|checking your browser" "$OUT/w${step}_texts.txt"; then
    echo "CAPTCHA OR BLOCK at step $step"; grep -i "captcha\|robot\|human\|cloudflare\|browser" "$OUT/w${step}_texts.txt" | head -5
    shot "blocked_$step"; break
  fi
  if grep -qi "Register\|Sign up\|Create one\|Create an account" "$OUT/w${step}_texts.txt"; then
    tap_re "Register|Sign up|Create one|Create an account" && { sleep 6; shot "w${step}_tap_register"; continue; }
  fi
  if [ "$(field_xy 1)" != "NOMATCH" ]; then
    fill_form
    shot "w${step}_filled"
    adb shell input tap 540 260; sleep 2
    if ! tap_re "Register|Sign up|Create account|Create|Submit|Log in|Login"; then
      adb shell input keyevent 66
    fi
    sleep 10; shot "w${step}_submitted"; continue
  fi
  if tap_re "Accept|Allow|Authorize|Agree|Log in|Login|Sign in" ; then
    sleep 8; shot "w${step}_tap"; continue
  fi
  sleep 5; shot "w${step}_idle"
done

# 4. the redirect and the token
resumed > "$OUT/resumed_final.txt"
sleep 8; shot lobby_after; texts lobby_after
grep -qi "signed in as" "$OUT/lobby_after_texts.txt" || fail "the lobby does not show a signed-in account"
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -a "SignInFlow\|LichessSignIn\|OnlineSession\|LichessAuth\|LichessClient" "$OUT/logcat_all.txt" > "$OUT/signin_log.txt" 2>&1
cat "$OUT/signin_log.txt"
grep -qi "token\|password" "$OUT/signin_log.txt" && fail "the log carries something it should not"
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in lobby web1 lobby_after; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
