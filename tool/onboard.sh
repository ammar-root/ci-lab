#!/bin/bash
# Full proof run: finish the app's onboarding, then check the drawer rows, the Sign in button
# and the OAuth return, with our own log lines as the evidence.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; ACT=${APP_COMPONENT:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell getprop ro.build.version.sdk > "$OUT/sdk_level.txt" 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
uidump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb shell cat /sdcard/ui.xml > "$OUT/$1.xml" 2>&1; }
# tap the centre of the first node whose text or content-desc matches $1
tap_text() {
  uidump tap_tmp
  local b
  b=$(grep -o "text=\"$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/tap_tmp.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  [ -z "$b" ] && b=$(grep -o "content-desc=\"$1\"[^>]*bounds=\"\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]\"" "$OUT/tap_tmp.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
  if [ -n "$b" ]; then set -- $b; adb shell input tap $(( ($1 + $3) / 2 )) $(( ($2 + $4) / 2 )); echo "tapped $b"; return 0; fi
  echo "no node for $1"; return 1
}
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; tail -1 "$OUT/install.log"
adb logcat -c; adb logcat -b crash -c
# 1. onboarding: the app shows "Pick your board style" then a level question
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" > "$OUT/s0.log" 2>&1; sleep 25; shot o0
for step in 1 2 3 4 5 6 7 8; do
  tap_text "CONTINUE" || tap_text "Continue" || tap_text "NEXT" || tap_text "Next" || tap_text "START" || tap_text "SKIP" || tap_text "Skip" || adb shell input keyevent 66
  sleep 6; shot "o$step"
done
uidump onboarded
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed_onboarded.txt" 2>&1
# 2. open the drawer and look for our rows
adb shell input keyevent 4; sleep 3
adb shell input swipe 2 1200 700 1200 300; sleep 4; shot d1_drawer
uidump drawer1
grep -c 'الأونلاين' "$OUT/drawer1.xml" > "$OUT/drawer1_arabic.txt" 2>&1
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/drawer_logs1.txt" 2>&1
adb shell input keyevent 4; sleep 2
adb shell input swipe 2 1200 700 1200 300; sleep 4; shot d2_drawer_reopen
uidump drawer2
grep -c 'الأونلاين' "$OUT/drawer2.xml" > "$OUT/drawer2_arabic.txt" 2>&1
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/drawer_logs2.txt" 2>&1
uidump drawer
grep -o 'text="[^"]*"' "$OUT/drawer.xml" | head -60 > "$OUT/drawer_texts.txt" 2>&1
grep -c 'الأونلاين' "$OUT/drawer.xml" > "$OUT/drawer_arabic.txt" 2>&1
cat "$OUT/drawer_arabic.txt"
adb shell input keyevent 4; sleep 2
adb logcat -d | grep -E "ChessisDrawer" > "$OUT/drawer_logs.txt" 2>&1
cat "$OUT/drawer_logs.txt"
# 3. the account screen and its Sign in button
adb shell am start -n "$ACT" > "$OUT/s1.log" 2>&1; sleep 10; shot c1_screen
tap_text "Sign in with Lichess" || { adb shell input keyevent 61; sleep 1; adb shell input keyevent 66; }
sleep 10; shot c2_after_signin
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed_after_signin.txt" 2>&1
cat "$OUT/resumed_after_signin.txt"
adb logcat -d > "$OUT/log_signin.txt" 2>&1
grep -E "ChessisOnline" "$OUT/log_signin.txt" | tail -20
# 4. the OAuth return
adb shell am start -n "$ACT" > /dev/null 2>&1; sleep 3
adb shell am start -a android.intent.action.VIEW -d "com.chessimprovement.chessis.online://oauth?code=testcode&state=teststate" "$PKG" > "$OUT/s3.log" 2>&1; sleep 8; shot c3_after_redirect
adb shell ps -A | grep chessis > "$OUT/ps_final.txt" 2>&1
adb shell dumpsys activity providers "$PKG" > "$OUT/providers.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d -b events 2>/dev/null | grep -E "am_crash|am_anr|am_proc_died|am_kill|am_proc_start" | grep -i chessis > "$OUT/events_chessis.txt" 2>&1
adb logcat -d > "$OUT/logcat_all.txt" 2>&1
grep -E "ChessisOnline|ChessisDrawer" "$OUT/logcat_all.txt" > "$OUT/our_logs.txt" 2>&1
cat "$OUT/our_logs.txt"; echo "--- crash ---"; cat "$OUT/crash_final.txt"; echo "--- events ---"; cat "$OUT/events_chessis.txt"
