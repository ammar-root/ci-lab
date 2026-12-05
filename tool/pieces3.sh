#!/bin/bash
# Lichess piece-set proof, take 3. The route is now proven end to end, so this run does it twice:
# English first, then Arabic after switching the app locale.
#   drawer > Settings > Board & pieces > top of page > Board Themes dialog
#   walk the piece row to a Lichess set, pick it, pick a board colour, close, screenshot the board
# Fails the job on any missing assertion or any FATAL EXCEPTION.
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
# uiautomator writes "&" as "&amp;"; unescape before matching or "Board & pieces" never matches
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
# the whole route to the Board Themes dialog, with the drawer opened and waited for
open_dialog() {
  local tag="$1"
  for attempt in 1 2 3; do
    tap_id btnOpenLeftMenu "${tag}_d$attempt"; sleep 3; texts "${tag}_d$attempt"
    if tap_id nav_settings "${tag}_s$attempt"; then break; fi
    adb shell input keyevent 4; sleep 2
    adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > /dev/null 2>&1; sleep 8
  done
  sleep 4; texts "${tag}_settings"
  tap_re "الرقعة والقطع|Board & pieces" || { for i in 1 2 3; do adb shell input swipe 540 700 540 2000 300; sleep 2; done; tap_re "الرقعة والقطع|Board & pieces" || { fail "$tag: could not open Board & pieces"; return 1; }; }
  sleep 4
  for i in 1 2 3 4 5; do adb shell input swipe 540 700 540 2000 300; sleep 2; done
  texts "${tag}_board_page"
  tap_re "سمات الرقعة|Board Themes" || { fail "$tag: Board Themes row not found"; return 1; }
  sleep 4; shot "${tag}_dialog"; texts "${tag}_dialog"
  return 0
}
# walk the piece row to a Lichess set and pick it, then a board colour, then close
pick_set() {
  local tag="$1" found=""
  shot "${tag}_dialog"; texts "${tag}_dialog"
  for i in $(seq 1 18); do
    found=$(grep -oiE 'celtic|anarcandy|staunty|spatial|rhosgfx|maestro|tatiana' "$OUT/${tag}_dialog_texts.txt" | head -1)
    [ -n "$found" ] && break
    adb shell input swipe 200 1885 950 1885 300; sleep 2
    shot "${tag}_scroll$i"; texts "${tag}_scroll$i"
    cp "$OUT/${tag}_scroll${i}_texts.txt" "$OUT/${tag}_dialog_texts.txt"
  done
  if [ -z "$found" ]; then fail "$tag: no Lichess set found in the piece list"; return 1; fi
  echo "Lichess set visible: $found"
  tap_re "^$found\$" || fail "$tag: could not tap the $found card"
  sleep 3; shot "${tag}_set_chosen"; texts "${tag}_set_chosen"
  tap_re "^(wood|green|orange|default)$" || echo "no board colour tapped"
  sleep 2; shot "${tag}_colour"
  tap_id ivClose "${tag}_close" || adb shell input keyevent 4
  sleep 4; shot "${tag}_board"; texts "${tag}_board"
  return 0
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb logcat -c; adb logcat -b crash -c
onboard

# --- English ---
if open_dialog en; then
  grep -qF "Choose Pieces Set" "$OUT/en_dialog_texts.txt" || fail "en: Choose Pieces Set missing from the dialog"
  pick_set en
fi

# --- Arabic ---
adb shell cmd locale set-app-locales "$PKG" --locales ar-EG > "$OUT/locale.log" 2>&1
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/start.log" 2>&1; sleep 18
if open_dialog ar; then
  grep -qF "اختر طقم القطع" "$OUT/ar_dialog_texts.txt" || fail "ar: اختر طقم القطع missing from the dialog"
  pick_set ar
fi

adb shell dumpsys activity activities | grep -E "topResumedActivity" > "$OUT/resumed.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
for f in en_dialog en_board ar_dialog ar_board; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing or empty"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
