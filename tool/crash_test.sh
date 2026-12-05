#!/bin/bash
# Zero-tap crash diagnosis: launch the screen, press its button with the keyboard, send the OAuth return intent.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; ACT=${APP_COMPONENT:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
timeout 120 adb wait-for-device
for i in $(seq 1 30); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; cat "$OUT/install.log"
adb shell dumpsys package "$PKG" > "$OUT/dumpsys_pkg.txt" 2>&1
grep -nE "DrawerRowsProvider|drawerrows|ShortcutPublisher|OnlineActivity" "$OUT/dumpsys_pkg.txt" | head -20 > "$OUT/registered_components.txt"
grep -nE "^ *(Application|android.app.Application|class=)|applicationInfo|className=" "$OUT/dumpsys_pkg.txt" | head -10 >> "$OUT/registered_components.txt"
cat "$OUT/registered_components.txt"
adb logcat -c
# 1. screen alone
adb shell am start -n "$ACT" > "$OUT/s1.log" 2>&1; sleep 12; shot c1_screen
adb logcat -d > "$OUT/log1_full.txt" 2>&1
# 2. press Sign in with the keyboard (focus the button, Enter)
adb shell input keyevent 61; sleep 1; shot c2_focus
adb shell input keyevent 66; sleep 10; shot c3_after_signin
adb shell dumpsys activity activities | grep -E "mResumedActivity" > "$OUT/resumed_after_signin.txt" 2>&1
adb logcat -d > "$OUT/log2_full.txt" 2>&1
# 3. the OAuth return, as the browser would deliver it
adb shell am start -n "$ACT" > /dev/null 2>&1; sleep 3
adb shell am start -a android.intent.action.VIEW -d "com.chessimprovement.chessis.online://oauth?code=testcode&state=teststate" "$PKG" > "$OUT/s3.log" 2>&1; sleep 10; shot c4_after_redirect
adb shell dumpsys activity activities | grep -E "mResumedActivity" > "$OUT/resumed_after_redirect.txt" 2>&1
adb logcat -d > "$OUT/log3_full.txt" 2>&1
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 15; shot c5_main
adb shell dumpsys activity providers "$PKG" > "$OUT/providers.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash.txt" 2>&1
grep -nE "FATAL EXCEPTION|AndroidRuntime|Process: |Caused by|at com.chessimprovement" "$OUT/log3_full.txt" | head -80 > "$OUT/fatal.txt"
cat "$OUT/fatal.txt"
