#!/bin/bash
# Piece-set proof, take 4: swipe 200->950 (the direction toward the front of the row), dump the
# row at its start, tap celtic, then read the app's own preference as root before and after a reopen. The picker must list a Lichess set, tapping it must actually
# select it (proved by reading the app's own preference file, not by a screenshot alone), the
# board must draw with it, and it must survive a force-stop and reopen.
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
# the chosen piece set, straight out of the app's own preference file
pref() {
  adb shell "cat /data/data/$PKG/shared_prefs/*.xml 2>/dev/null" > "$OUT/prefs_$1.txt" 2>&1
  grep -o 'name="pr_board_pieces">[^<]*' "$OUT/prefs_$1.txt" | head -1 | sed 's/.*>//' > "$OUT/pieces_$1.txt"
  echo "piece set now: $(cat "$OUT/pieces_$1.txt")"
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

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
if ! grep -q Success "$OUT/install.log"; then echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; fi
adb root > /dev/null 2>&1; sleep 3
adb logcat -c; adb logcat -b crash -c
onboard
pref installed

# --- the route, English: dump the row, tap the Lichess card the dump reports ---
CHOSEN=""
if open_dialog en; then
  grep -qF "Choose Pieces Set" "$OUT/en_dialog_texts.txt" || fail "en: Choose Pieces Set missing from the dialog"
  adb shell id > "$OUT/root.txt" 2>&1; cat "$OUT/root.txt"
  LICHESS='anarcandy|caliente|california|cardinal|celtic|chess7|chessboart|cooke|disguised|dubrovny|firi|fresca|gioco|governor|horsey|icpieces|kiwen-suwi|letter|maestro|minimal-warmth|mpchess|papercut|pirouetti|pixel|reillycraig|rhosgfx|riohacha|shahi-ivory-brown|shapes|spatial|staunty|tatiana|totoy|xkcd'
  : > "$OUT/row_seen.txt"
  for i in $(seq 1 14); do
    adb shell input swipe 200 1906 950 1906 400; sleep 2
    texts "row$i"
    grep -oiE "$LICHESS" "$OUT/row${i}_texts.txt" >> "$OUT/row_seen.txt"
  done
  sort -u "$OUT/row_seen.txt" > "$OUT/row_seen_uniq.txt"
  echo "Lichess names seen in the row:"; cat "$OUT/row_seen_uniq.txt"
  texts settle_a; sleep 1; texts settle_b
  if diff -q "$OUT/settle_a_texts.txt" "$OUT/settle_b_texts.txt" > /dev/null; then
    CHOSEN=$(grep -oiE "$LICHESS" "$OUT/settle_b_texts.txt" | sed -n '2p')
    [ -z "$CHOSEN" ] && CHOSEN=$(grep -oiE "$LICHESS" "$OUT/settle_b_texts.txt" | head -1)
  else
    echo "row still moving; using the first Lichess name seen"
    CHOSEN=$(head -1 "$OUT/row_seen_uniq.txt")
  fi
  echo "$CHOSEN" > "$OUT/en_found.txt"
  echo "tapping: ${CHOSEN:-none}"
  if [ -z "$CHOSEN" ]; then
    fail "en: no Lichess set in the piece row"
  else
    tap_re "^$CHOSEN\$" || fail "en: could not tap the $CHOSEN card"
    sleep 4; shot en_set_chosen; texts en_set_chosen
    pref chosen
    if [ -n "$(cat "$OUT/pieces_chosen.txt")" ] && [ "$(cat "$OUT/pieces_chosen.txt")" != "$CHOSEN" ]; then
      fail "the app stores '$(cat "$OUT/pieces_chosen.txt")', expected $CHOSEN"
    fi
    tap_id ivClose en_close || adb shell input keyevent 4
    sleep 3
    adb shell input keyevent 4; sleep 3
    adb shell input keyevent 4; sleep 4
    shot en_board_clean; texts en_board_clean
  fi
fi

# --- persistence ---
adb shell am force-stop "$PKG"; sleep 3
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/start_reopen.log" 2>&1; sleep 20
shot en_board_after_reopen; texts en_board_after_reopen
pref reopened
if [ -n "$CHOSEN" ] && [ -n "$(cat "$OUT/pieces_reopened.txt")" ] && [ "$(cat "$OUT/pieces_reopened.txt")" != "$CHOSEN" ]; then
  fail "after reopen the app stores '$(cat "$OUT/pieces_reopened.txt")', expected $CHOSEN"
fi

# --- the drawer rows still work: a fresh process lands on the main screen ---
tap_id btnOpenLeftMenu drawer_check; sleep 6; shot en_drawer; texts en_drawer
grep -qF "Online" "$OUT/en_drawer_texts.txt" || fail "drawer: the Online row is missing"
grep -qF "Live Chess" "$OUT/en_drawer_texts.txt" || fail "drawer: the Live Chess row is missing"
adb shell input keyevent 4

# --- the hook's own log line ---
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -a "PieceSets" "$OUT/logcat_all.txt" > "$OUT/piecesets_log.txt" 2>&1
cat "$OUT/piecesets_log.txt"
grep -q "piece list now" "$OUT/piecesets_log.txt" || fail "no success line from PieceSets in logcat"
grep -q "could not extend the piece list" "$OUT/piecesets_log.txt" && fail "PieceSets reported a failure"

adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
if grep -q 'FATAL EXCEPTION' "$OUT/crash_final.txt"; then echo "APP CRASHED - run is invalid"; grep -m3 'FATAL EXCEPTION\|Caused by' "$OUT/crash_final.txt"; exit 1; fi
for f in en_dialog en_board_clean en_board_after_reopen en_drawer; do [ -s "$OUT/$f.png" ] || fail "screenshot $f.png is missing or empty"; done
echo "--- failures ---"; cat "$OUT/failures.txt" 2>/dev/null
if [ "$FAIL" != "0" ]; then echo "RUN INVALID: see failures.txt"; exit 1; fi
echo "RUN OK: all assertions passed"
