#!/bin/bash
# live88: the new Online home built from the real site (light theme, 12-tile grid, action rows).
# Captures the screen, the label dump, and the challenge sheet opened from the action row.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1
  python3 - "$OUT/$1.xml" > "$OUT/$1_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:70],'|',m.group(2))
PY
  cat "$OUT/$1_texts.txt"
}
# centre of the element whose text starts with $1, read from the dump named $2
tap_target() {
  python3 - "$OUT/$2_texts.txt" "$1" <<'PY'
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
settle() {
  for i in $(seq 1 10); do
    texts "s$i"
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

adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
settle
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 10
settle
shot "home"
texts "home_t"

# the other two tabs, so the frame set proves all three have a real screen behind them
LB=$(tap_target "الصالة" "home_t") || LB=""
if [ -n "$LB" ]; then echo "lobby tab: $LB"; adb shell input tap $LB; sleep 5; shot "tab_lobby"; texts "lobby_t"; fi
CR=$(tap_target "مراسلة" "home_t") || CR=""
if [ -n "$CR" ]; then echo "corr tab: $CR"; adb shell input tap $CR; sleep 5; shot "tab_correspondence"; texts "corr_t"; fi
PA=$(tap_target "مزاوجة سريعة" "home_t") || PA=""
if [ -n "$PA" ]; then echo "pairing tab: $PA"; adb shell input tap $PA; sleep 3; fi

CH=$(tap_target "تحدَّ صديقًا" "home_t") || CH=""
if [ -n "$CH" ]; then echo "challenge row from dump: $CH"; else CH="540 1750"; echo "challenge row fallback: $CH"; fi
adb shell input tap $CH
sleep 4
shot "challenge_sheet"
texts "challenge_t"

echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -6
echo "RUN OK"
