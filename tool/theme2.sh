#!/bin/bash
# Theme mechanism proof with Liquid Glass: the app in its own dark skin, then the same app with
# our skin set to liquidglass. Two screens: the analysis board and the drawer. If the pass takes
# on both, the mechanism is real; whatever resists it is named in the report.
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
# writes our skin preference as root, the way the picker will write it later
set_skin() {
  local name="$1"
  adb shell "mkdir -p /data/data/$PKG/shared_prefs"
  adb shell "cat > /data/data/$PKG/shared_prefs/ammar_skin.xml" <<XML
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="skin">$name</string>
</map>
XML
  local u g
  u=$(adb shell stat -c %u /data/data/$PKG | tr -d '\r')
  g=$(adb shell stat -c %g /data/data/$PKG | tr -d '\r')
  adb shell "chown $u:$g /data/data/$PKG/shared_prefs/ammar_skin.xml"
  adb shell "chmod 660 /data/data/$PKG/shared_prefs/ammar_skin.xml"
  adb shell "restorecon /data/data/$PKG/shared_prefs/ammar_skin.xml" 2>/dev/null || true
  adb shell "cat /data/data/$PKG/shared_prefs/ammar_skin.xml" > "$OUT/skin_file_$name.txt" 2>&1
  cat "$OUT/skin_file_$name.txt"
  adb shell am force-stop "$PKG"; sleep 3
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/start_$name.log" 2>&1; sleep 20
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 3; adb shell id > "$OUT/root.txt" 2>&1
adb logcat -c; adb logcat -b crash -c
onboard

# helpers. The app answers the back key on the board with an exit dialog, so back is only used to
# close the drawer and the dialog is dismissed with NO. The start screen is not deterministic, so
# the script first walks back to the analysis board.
drawer_open() { texts "$1"; grep -q "Games Archive" "$OUT/$1_texts.txt"; }
dismiss_exit() {
  texts "$1"
  if grep -q "Do you want to Exit" "$OUT/$1_texts.txt"; then tap_re "NO"; sleep 2; fi
  return 0
}
ensure_board() {
  local i
  for i in 1 2 3 4 5; do
    texts pre
    grep -q "Engine Paused" "$OUT/pre_texts.txt" && { echo "on the analysis board"; return 0; }
    tap_id ibBackArrow pre && { sleep 3; continue; }
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
  done
  fail "could not reach the analysis board"; return 1
}
open_drawer() {
  local tag="$1" i
  for i in 1 2 3; do
    drawer_open "chk_$tag" && return 0
    tap_id btnOpenLeftMenu "$tag"; sleep 5
  done
  drawer_open "chk_$tag" && return 0
  fail "the drawer would not open ($tag)"; return 1
}
close_drawer() {
  local tag="$1" i
  for i in 1 2 3; do
    drawer_open "chk_$tag" || return 0
    # the drawer is 735 of 1080 wide: tap the scrim well clear of it, never a row
    adb shell input tap 900 1300; sleep 3
  done
  drawer_open "chk_$tag" && { fail "the drawer would not close ($tag)"; return 1; }
  return 0
}
no_exit_dialog() { grep -q "Do you want to Exit" "$OUT/$1_texts.txt" && fail "an exit dialog is on screen ($1)"; return 0; }

# 1. the app as it ships, its own dark skin: board first, then the drawer
ensure_board
close_drawer ref; texts ref_board; no_exit_dialog ref_board
shot glass_off_board
open_drawer ref && { shot glass_off_drawer; no_exit_dialog ref_drawer; }
close_drawer ref2

# 2. our Liquid Glass skin: applied by our code at process start and on every layout pass
set_skin liquidglass
ensure_board
close_drawer glass
texts glass_board; no_exit_dialog glass_board
shot glass_board
open_drawer glass && { shot glass_drawer; no_exit_dialog glass_drawer; }
tap_re "Settings" || fail "no Settings row in the drawer"
sleep 6; shot glass_settings; texts glass_settings
grep -q "Board & pieces" "$OUT/glass_settings_texts.txt" || fail "Settings did not open"

# 3. our code's own log
adb logcat -d -s SkinsBG:* > "$OUT/skins_bg.txt" 2>&1 || true
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -a "Skins" "$OUT/logcat_all.txt" > "$OUT/skins_log.txt" 2>&1
cat "$OUT/skins_log.txt"
grep -q "skin installed: liquidglass" "$OUT/skins_log.txt" || fail "the skin engine did not read the liquidglass skin at start"
grep -q "painted .* with liquidglass" "$OUT/skins_log.txt" || fail "the recolour pass never ran on a screen"
grep -q "could not install the skin" "$OUT/skins_log.txt" && fail "the skin engine reported a failure"

adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in glass_off_board glass_off_drawer glass_board glass_drawer glass_settings; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
