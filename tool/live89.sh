#!/bin/bash
# live89: proves each element of the rebuilt Online home does its job on the bench.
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
tap_target() {
  python3 - "$OUT/$2_texts.txt" "$1" <<'PY'
import re,sys
p,pat=sys.argv[1],sys.argv[2]
try: s=open(p).read()
except Exception: sys.exit(1)
for line in s.splitlines():
    if '|' not in line: continue
    label,box=line.split('|',1)
    if re.search(pat,label.strip()):
        m=re.findall(r'\d+',box)
        if len(m)==4:
            print((int(m[0])+int(m[2]))//2, (int(m[1])+int(m[3]))//2); sys.exit(0)
sys.exit(1)
PY
}
settle() {
  for i in $(seq 1 10); do
    texts "s$i"
    grep -q "Pick your board style" "$OUT/s${i}_texts.txt" 2>/dev/null && { adb shell input tap 540 2237; sleep 4; continue; }
    grep -q "New to chess" "$OUT/s${i}_texts.txt" 2>/dev/null && { adb shell input tap 372 926; sleep 5; continue; }
    grep -q "ACCEPT CHALLENGE\|Kanya wants" "$OUT/s${i}_texts.txt" 2>/dev/null && { adb shell input tap 943 807; sleep 3; continue; }
    return 0
  done
}
tap() {
  local p="$1" d="$2" n="$3" w="${4:-4}"
  local xy; xy=$(tap_target "$p" "$d") || { echo "$n: not found"; return 1; }
  echo "$n: tap at $xy"
  adb shell input tap $xy; sleep "$w"
  return 0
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
shot "01_home"; texts "home_t"

tap "^(Lobby|الصالة)$" home_t "02_lobby_tab" 6 && { shot "02_lobby_tab"; texts "lobby_t"; }
tap "^(Correspondence|مراسلة)$" home_t "03_corr_tab" 6 && { shot "03_corr_tab"; texts "corr_t"; }
tap "^(Quick pairing|مزاوجة سريعة)$" home_t "04_pairing_again" 4 && { shot "04_pairing_again"; texts "pair_t"; }

tap "Create a lobby game|أنشئ لعبة ردهة" pair_t "05_create_lobby" 5 && { shot "05_create_lobby_sheet"; texts "create_t"; adb shell input keyevent 4; sleep 2; }

tap "Challenge a friend|تحدَّ صديقًا" pair_t "06_challenge_row" 5 && { shot "06_challenge_sheet"; texts "challenge_t"; adb shell input keyevent 4; sleep 2; }

tap "^3\\+0$" pair_t "07_blitz_tile" 5 && { shot "07_tile_sheet"; texts "tile_t"; }

echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -6
echo "RUN OK"
