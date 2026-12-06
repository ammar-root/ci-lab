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

# Online proof: the account screen, the sign-in hand-off, and the game screen rendering.
ensure_board_online() {
  local i
  for i in 1 2 3 4; do
    texts pre
    grep -q "Engine Paused" "$OUT/pre_texts.txt" && return 0
    tap_id ibBackArrow pre && { sleep 3; continue; }
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 6
  done
  fail "could not reach the analysis board"; return 1
}
open_drawer_online() {
  local i
  for i in 1 2 3; do
    texts chk
    grep -q "Games Archive" "$OUT/chk_texts.txt" && return 0
    tap_id btnOpenLeftMenu chk; sleep 5
  done
  fail "the drawer would not open"; return 1
}

ensure_board_online
open_drawer_online
tap_re "Online" || fail "no Online row in the drawer"
sleep 7; shot online_account; texts online_account
grep -qi "Online" "$OUT/online_account_texts.txt" || fail "the Online row opened nothing"

tap_re "SIGN IN" || echo "no sign-in button on the account screen"
sleep 10; shot online_signin; texts online_signin
adb shell dumpsys activity activities > "$OUT/online_tasks.txt" 2>&1
grep -E "mResumedActivity|ResumedActivity" "$OUT/online_tasks.txt" | head -5

adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" \
  --es gameId testgame --es color white --es opponent Tester > "$OUT/online_game_start.log" 2>&1
sleep 8; shot online_game; texts online_game
adb logcat -d -s OnlineSession:* OnlineGame:* AndroidRuntime:E > "$OUT/online_game_log.txt" 2>&1 || true
grep -q "FATAL EXCEPTION" "$OUT/online_game_log.txt" && fail "the game screen crashed"
grep -q "not signed in to Lichess" "$OUT/online_game_texts.txt" || fail "the game screen lost its honest refusal text"

# the lobby on its own, signed out: it must render and say so
adb shell am force-stop "$PKG"; sleep 2
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" > "$OUT/online_lobby_start.log" 2>&1
sleep 8; shot online_lobby; texts online_lobby
adb logcat -d -s AndroidRuntime:E > "$OUT/online_lobby_log.txt" 2>&1 || true
grep -q "FATAL EXCEPTION" "$OUT/online_lobby_log.txt" && fail "the lobby crashed"

echo "online proof finished, failures=$FAIL"
[ "$FAIL" = "0" ] || exit 1
exit 0

