#!/bin/bash
# live127: probe v3 - every painted image on the lobby, a puzzle page and a game page, plus the page language state.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
anr() { if adb shell dumpsys window windows 2>/dev/null | grep -q "Application Not Responding"; then adb shell input tap 334 1359; sleep 2; fi; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20; anr
adb shell input tap 540 2238; sleep 6; anr
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 16; anr
shot "01_lobby"
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/training" -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/am2.log" 2>&1
sleep 14; anr
shot "02_puzzle"
adb shell am start -a android.intent.action.VIEW -d "https://lichess.org/analysis" -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/am3.log" 2>&1
sleep 14; anr
shot "03_analysis"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep "SAC PROBE" "$OUT/logcat.txt" > "$OUT/probe.txt"
echo "--- probe lines: $(wc -l < "$OUT/probe.txt")"
python3 - <<'PY'
import json,re
lines=[l for l in open('probe.txt',encoding='utf-8',errors='replace')]
buf=''
out=[]
for l in lines:
    m=re.search(r'SAC PROBE(\+?) (\{.*)$', l)
    if not m: continue
    if m.group(1)=='' :
        if buf: out.append(buf)
        buf=m.group(2)
    else:
        buf+=m.group(2)
if buf: out.append(buf)
for b in out:
    try: d=json.loads(b)
    except Exception: continue
    bf=d.get('boardFacts') or {}
    print('PATH', bf.get('path'), 'lang', bf.get('lang'), 'ls', bf.get('ls'))
    for p in bf.get('painted',[])[:14]: print('   PAINT', p)
PY
echo "RUN OK"
