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

ensure_board() {
  local i
  for i in 1 2 3 4 5; do
    texts pre
    grep -qE "Engine Paused|depth: [0-9]|Best move" "$OUT/pre_texts.txt" && { echo "on the analysis board"; return 0; }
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
close_drawer() {
  local i
  for i in 1 2 3; do
    texts chk
    grep -q "Games Archive" "$OUT/chk_texts.txt" || return 0
    adb shell input tap 900 1300; sleep 3
  done
  return 0
}


anims() { adb shell settings put global animator_duration_scale "$1"; }
front() { adb shell dumpsys activity activities 2>/dev/null | grep -E "ResumedActivity" | head -2 > "$OUT/front_$1.txt"; echo "-- front $1 --"; cat "$OUT/front_$1.txt"; }
open_live() {
  local i
  for i in 1 2 3; do
    texts cur
    grep -q "A bot game" "$OUT/cur_texts.txt" && { echo "the Live entry screen is in front"; return 0; }
    echo "Live is not in front (attempt $i); reopening it from the drawer"
    open_drawer && { tap_re "Live Chess" && sleep 6; }
    sleep 2
  done
  return 1
}


# ---------------------------------------------------------------- Online module proof
# The Online lobby is drawn in code by our own dex, so uiautomator can read every string on it.
# Nothing here touches Live: this run is only about the lobby in English and in Arabic.

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 4; adb wait-for-device
adb shell cmd overlay enable --user 0 com.android.internal.systemui.navbar.threebutton > /dev/null 2>&1
adb logcat -c
onboard

open_drawer() {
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
    open_drawer; sleep 2
  done
  return 1
}
drew() {
  grep -qE "Lichess|ليتشيس" "$OUT/$1_texts.txt" || fail "the lobby did not draw ($1)"
}
scroll_bottom() {
  local i
  for i in 1 2 3 4; do adb shell input swipe 540 1750 540 700 300; sleep 2; done
}

# 1. the drawer, and the lobby it opens, in English
open_drawer || fail "the drawer would not open"
shot o_drawer_en; texts o_drawer_en
grep -q "Online" "$OUT/o_drawer_en_texts.txt" || fail "no Online row in the English drawer"
tap_row "Online" || fail "could not tap the Online row"
sleep 7; shot o_lobby_en; texts o_lobby_en; drew o_lobby_en
front lobby_en
adb logcat -d -s ChessisOnlineLobby > "$OUT/lobby_en.log" 2>&1
adb shell input swipe 540 1750 540 700 300; sleep 2
shot o_lobby_en_mid; texts o_lobby_en_mid
scroll_bottom
shot o_lobby_en_bottom; texts o_lobby_en_bottom

# 2. the same screens in Arabic: a per-app locale is exactly the configuration the app itself sees
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell cmd locale get-app-locales "$PKG" >> "$OUT/locale.log" 2>&1
cat "$OUT/locale.log"
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 20
open_drawer || fail "the drawer would not open in Arabic"
shot o_drawer_ar; texts o_drawer_ar
grep -q "الأونلاين" "$OUT/o_drawer_ar_texts.txt" || fail "no Arabic Online row in the drawer"
tap_row "الأونلاين" || fail "could not tap the Arabic Online row"
sleep 7; shot o_lobby_ar; texts o_lobby_ar; drew o_lobby_ar
front lobby_ar
adb logcat -d -s ChessisOnlineLobby > "$OUT/lobby_ar.log" 2>&1
adb shell input swipe 540 1750 540 700 300; sleep 2
shot o_lobby_ar_mid; texts o_lobby_ar_mid
scroll_bottom
shot o_lobby_ar_bottom; texts o_lobby_ar_bottom

# 3. which way the two layouts lean: the same node in English and in Arabic, by its x centre
python3 - "$OUT/o_lobby_en_texts.txt" "$OUT/o_lobby_ar_texts.txt" > "$OUT/rtl.txt" 2>&1 <<'PY'
import re,sys
for tag,p in (('EN',sys.argv[1]),('AR',sys.argv[2])):
    print('--', tag)
    for line in open(p,encoding='utf-8',errors='replace'):
        m=re.match(r'(.*?) \| \[(\d+),(\d+)\]\[(\d+),(\d+)\]',line.strip())
        if m:
            x1,y1,x2,y2=map(int,m.groups()[1:])
            print('%6.0f %6.0f  %s' % ((x1+x2)/2,(y1+y2)/2, m.group(1)[:50]))
PY
cat "$OUT/rtl.txt"

# 4. nothing crashed, and every frame we came for exists
adb logcat -d -b crash > "$OUT/crash.txt" 2>&1
grep -q "FATAL EXCEPTION" "$OUT/crash.txt" && fail "the app crashed"
for f in o_drawer_en o_lobby_en o_lobby_en_mid o_lobby_en_bottom o_drawer_ar o_lobby_ar o_lobby_ar_mid o_lobby_ar_bottom; do
  [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"
done
if [ "$FAIL" = "0" ]; then
  echo "RUN OK: the Online lobby drew in English and in Arabic, top and bottom, nothing crashed"
else
  echo "RUN FAILED"; cat "$OUT/failures.txt"; exit 1
fi
