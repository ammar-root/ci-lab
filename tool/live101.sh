#!/bin/bash
# live101: the bot-challenge sheet does not close to taps. What does?
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>/dev/null; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
for i in $(seq 1 30); do adb shell cmd package list packages 2>/dev/null | grep -q android && break; sleep 4; done
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 14
adb shell input tap 540 2240; sleep 4     # board style CONTINUE
adb shell input tap 372 926; sleep 6      # level: New to chess
dump "a_sheet"; shot "a_sheet"
echo "--- full node list of the sheet (class, bounds, text, clickable, enabled):"
python3 - "$OUT/a_sheet.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
for m in re.finditer(r'<node[^>]*>',x):
    tag=m.group(0)
    g=lambda k: (re.search(k+r'="([^"]*)"',tag).group(1) if re.search(k+r'="([^"]*)"',tag) else '')
    print('%s %s click=%s en=%s pkg=%s | %s' % (g('class').split('.')[-1], g('bounds'), g('clickable'), g('enabled'), g('package').split('.')[-1], (g('text') or g('content-desc'))[:30]))
PY
echo "--- press back on the sheet"
adb shell input keyevent 4; sleep 3; shot "b_after_back"; dump "b_after_back"
echo "b texts: $(python3 - "$OUT/b_after_back.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
print(' | '.join([m.group(1)[:26] for m in re.finditer(r'text="([^"]+)"',x)][:12]))
PY
)"
echo "--- tap ACCEPT CHALLENGE at 539,1481"
adb shell input tap 539 1481; sleep 5; shot "c_after_accept"; dump "c_after_accept"
echo "c texts: $(python3 - "$OUT/c_after_accept.xml" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
print(' | '.join([m.group(1)[:26] for m in re.finditer(r'text="([^"]+)"',x)][:12]))
PY
)"
echo "--- window stack:"
adb shell dumpsys window windows 2>/dev/null | grep -a -E "Window #|mCurrentFocus|mFocusedApp" | head -8
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "RUN OK"
