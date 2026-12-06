#!/bin/bash
# Online game screen with no session: it must say the account is missing and offer sign-in,
# instead of drawing "Opponent 0.0" over a dead board. No stream may be opened without a session.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
FAIL=0
fail() { echo "PROOF FAILED: $*" | tee -a "$OUT/failures.txt"; FAIL=1; }
sha256sum "$APK" > "$OUT/apk_sha256.txt"; stat -c '%s' "$APK" > "$OUT/apk_bytes.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb root > /dev/null 2>&1; sleep 3; adb shell id > "$OUT/root.txt" 2>&1
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineGameActivity" --es gameId testgame --es color white > "$OUT/start.log" 2>&1
sleep 10
adb exec-out screencap -p > "$OUT/g_signedout.png"
adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/g_ui.xml" 2>&1
python3 - "$OUT/g_ui.xml" > "$OUT/g_texts.txt" <<'PY'
import re,sys
x=open(sys.argv[1],encoding='utf-8',errors='replace').read()
x=x.replace('&amp;','&').replace('&lt;','<').replace('&gt;','>').replace('&quot;','"').replace('&#10;',' ')
for m in re.finditer(r' text="([^"]+)"[^>]*bounds="(\[[0-9,\]\[]*\])"',x):
    print(m.group(1)[:60],'|',m.group(2))
PY
cat "$OUT/g_texts.txt"
grep -qiE "not signed in|لم تسجل" "$OUT/g_texts.txt" || fail "the game screen does not say the account is missing"
grep -qiE "sign in|تسجيل الدخول" "$OUT/g_texts.txt" || fail "no sign-in action on the game screen"
grep -qE "Opponent|الخصم" "$OUT/g_texts.txt" && fail "the dead board is still drawn with no session"
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -q "stream GET" "$OUT/logcat.txt" && fail "the screen opened a stream with no session"
grep -q "board/game/stream/" "$OUT/logcat.txt" && echo "new stream path appears in the log"
cat "$OUT/failures.txt" 2>/dev/null
echo "FAIL=$FAIL"
exit $FAIL
