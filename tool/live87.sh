#!/bin/bash
# live87: proves the frame-sequence harness for the two Online-lobby motions.
# Opens the lobby, records the screen while the 10+0 tile is tapped, and pulls the recording so the
# tile-to-bar collapse and the sweep under the seeking bar can be read frame by frame.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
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

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow >/dev/null 2>&1

settle() {
  for i in $(seq 1 10); do
    uidump "s$i"
    if grep -q "Pick your board style" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 540 2237; sleep 4; continue
    fi
    if grep -q "New to chess" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 372 926; sleep 5; continue
    fi
    if grep -q "ACCEPT CHALLENGE\|Kanya wants" "$OUT/s${i}_texts.txt" 2>/dev/null; then
      adb shell input tap 943 807; sleep 3; continue
    fi
    return 0
  done
}

# Centre of the tile whose label is $1, read from the dump. The dump goes stale on some screens, so
# the caller keeps a fixed coordinate as a fallback and the frame proves which one was used.
tap_target() {
  python3 - "$OUT/lobby_t_texts.txt" "$1" <<'PY'
import re,sys
p,txt=sys.argv[1],sys.argv[2]
try: s=open(p).read()
except Exception: sys.exit(1)
for line in s.splitlines():
    if line.startswith(txt) and '|' in line:
        m=re.findall(r'\d+',line.split('|')[1])
        if len(m)==4:
            print((int(m[0])+int(m[2]))//2, (int(m[1])+int(m[3]))//2); sys.exit(0)
sys.exit(1)
PY
}

adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
settle
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 10
settle
shot "lobby_before"
texts "lobby_t"

TAP=$(tap_target "10+0") || TAP=""
if [ -n "$TAP" ]; then echo "tile 10+0 from dump: $TAP"; else TAP="540 1140"; echo "tile 10+0 from fallback: $TAP"; fi
echo "$TAP" > "$OUT/tap_point.txt"

# The recording is the evidence: stills sampled by hand are slower than a 240ms transition.
adb shell rm -f /sdcard/seq.mp4 >/dev/null 2>&1
( adb shell screenrecord --time-limit 8 --bit-rate 8000000 /sdcard/seq.mp4 >/dev/null 2>&1 ) &
REC=$!
sleep 2
echo "tapping at $(date +%s.%N)"
adb shell input tap $TAP
sleep 1
shot "after_tap_1s"
sleep 1
shot "after_tap_2s"
wait $REC
sleep 2
adb pull /sdcard/seq.mp4 "$OUT/seq.mp4" 2>&1 | tail -1
ls -la "$OUT/seq.mp4" 2>/dev/null
sleep 2
shot "seek_settled"
texts "seek_t"

echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -6
echo "RUN OK"
