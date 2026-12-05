#!/bin/bash
# API 34 (Android 14) crash hunt: launch the account screen, press Sign in, return from the browser.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; ACT=${APP_COMPONENT:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell getprop ro.build.version.sdk > "$OUT/sdk_level.txt" 2>&1
adb shell getprop ro.product.cpu.abilist > "$OUT/abilist.txt" 2>&1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump_crash() { adb logcat -d -b crash > "$OUT/crash_$1.txt" 2>&1; adb logcat -d -b events 2>/dev/null | grep -E "am_crash|am_anr|am_proc_died" > "$OUT/events_$1.txt" 2>&1; }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; cat "$OUT/install.log"
adb shell dumpsys package "$PKG" > "$OUT/dumpsys_pkg.txt" 2>&1
grep -nE "DrawerRowsProvider|drawerrows|ShortcutPublisher|OnlineActivity" "$OUT/dumpsys_pkg.txt" | head -20 > "$OUT/registered_components.txt"
cat "$OUT/registered_components.txt"
adb logcat -c
adb logcat -b crash -c
# 1. the account screen on its own
adb shell am start -n "$ACT" > "$OUT/s1.log" 2>&1; sleep 12; shot c1_screen
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed1.txt" 2>&1
adb shell ps -A | grep chessis > "$OUT/ps1.txt" 2>&1
dump_crash 1
adb logcat -d > "$OUT/log1_full.txt" 2>&1
# 2. find the Sign in button and tap it, then try the keyboard as a fallback
adb shell uiautomator dump /sdcard/ui1.xml >/dev/null 2>&1
adb shell cat /sdcard/ui1.xml > "$OUT/ui1.xml" 2>&1
BOUNDS=$(grep -o 'text="Sign in with Lichess"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/ui1.xml" | grep -o 'bounds="[^"]*"' | head -1 | sed 's/bounds="\[\([0-9]*\),\([0-9]*\)\]\[\([0-9]*\),\([0-9]*\)\]"/\1 \2 \3 \4/')
if [ -n "$BOUNDS" ]; then
  set -- $BOUNDS; X=$(( ($1 + $3) / 2 )); Y=$(( ($2 + $4) / 2 ))
  echo "tap at $X $Y" > "$OUT/tap.txt"
  adb shell input tap "$X" "$Y"; sleep 8; shot c2_after_tap
  adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed2_tap.txt" 2>&1
  dump_crash 2
fi
adb shell input keyevent 61; sleep 1; shot c3_focus
adb shell input keyevent 66; sleep 10; shot c4_after_enter
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed3_enter.txt" 2>&1
adb shell ps -A | grep chessis > "$OUT/ps3.txt" 2>&1
dump_crash 3
adb logcat -d > "$OUT/log2_full.txt" 2>&1
grep -iE "background activity|BackgroundActivity|blocked|abort" "$OUT/log2_full.txt" | grep -i chessis | head -20 > "$OUT/bgstart.txt" 2>&1
# 3. the OAuth return, exactly as the browser would deliver it
adb shell am start -n "$ACT" > /dev/null 2>&1; sleep 3
adb shell am start -a android.intent.action.VIEW -d "com.chessimprovement.chessis.online://oauth?code=testcode&state=teststate" "$PKG" > "$OUT/s3.log" 2>&1; sleep 10; shot c5_after_redirect
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed4_redirect.txt" 2>&1
adb shell ps -A | grep chessis > "$OUT/ps4.txt" 2>&1
adb shell dumpsys activity processes "$PKG" > "$OUT/processes4.txt" 2>&1
adb shell dumpsys activity activities | grep -E "chessis|Task\{" > "$OUT/tasks4.txt" 2>&1
dump_crash 4
adb logcat -d > "$OUT/log3_full.txt" 2>&1
# 4. the app's own screen afterwards, to see whether the process survived
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 15; shot c6_main
adb shell dumpsys activity providers "$PKG" > "$OUT/providers.txt" 2>&1
adb shell ps -A | grep chessis > "$OUT/ps.txt" 2>&1
dump_crash 5
adb logcat -d -b all > "$OUT/logcat_all.txt" 2>&1
adb logcat -d -b events 2>/dev/null | grep -E "am_crash|am_anr|am_proc_died|am_kill|am_proc_start" | grep -i chessis > "$OUT/events_chessis.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
grep -nE "ChessisOnline|ChessisDrawer" "$OUT/logcat_all.txt" | head -60 > "$OUT/our_logs.txt" 2>&1
grep -nE "FATAL EXCEPTION|AndroidRuntime|Process: |Caused by|at com.chessimprovement" "$OUT/logcat_all.txt" | head -100 > "$OUT/fatal.txt"
cat "$OUT/events_chessis.txt"; echo "--- our logs ---"; cat "$OUT/our_logs.txt"
cat "$OUT/fatal.txt"
