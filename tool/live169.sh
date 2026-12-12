#!/bin/bash
# live169: the sign-in gate - system browser at the real origin, and the redirect coming back.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
SIGNIN=com.chessimprovement.chessis.online.LichessSignInActivity
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell am start -n "$PKG/$SIGNIN" > "$OUT/am1.log" 2>&1
sleep 16
shot "s1_browser"
adb shell dumpsys window windows 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" > "$OUT/focus_browser.txt" 2>&1
adb shell am start -a android.intent.action.VIEW -d "com.chessimprovement.chessis.online://oauth?code=benchcode&state=benchstate" > "$OUT/am2.log" 2>&1
sleep 8
shot "s2_after_redirect"
adb shell dumpsys window windows 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" > "$OUT/focus_after.txt" 2>&1
adb logcat -d > "$OUT/logcat.txt" 2>&1
grep -iE "SignInFlow|LichessSignIn|handleRedirect|oauth" "$OUT/logcat.txt" | tail -20 > "$OUT/logcat_tail.txt"
