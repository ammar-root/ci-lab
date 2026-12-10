#!/bin/bash
# live94: page edits, the credential-page guard, and back walking the site.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 16
shot "01_home"
adb shell input swipe 540 1500 540 900 400; sleep 3
shot "02_home_scrolled"
echo "--- back to the top"
adb shell input swipe 540 700 540 1700 400; sleep 2
adb shell input swipe 540 700 540 1700 400; sleep 2
echo "--- tap SIGN IN (login page: no edits, origin shown)"
adb shell input tap 580 250; sleep 9
shot "03_login_page"
echo "--- back out of the login page"
adb shell input keyevent 4; sleep 5
shot "04_back_from_login"
echo "--- Lobby tab, then back: should return to quick pairing"
adb shell input tap 539 360; sleep 5
shot "05_lobby_tab"
adb shell input keyevent 4; sleep 5
shot "06_back_from_lobby"
echo "--- background 12s, then return"
adb shell input keyevent 3; sleep 12
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 5
shot "07_after_background"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "--- injection log:"; adb logcat -d 2>/dev/null | grep -a 'SAC ' | sed 's/.*SAC //' | tail -10
echo "--- webview errors:"; adb logcat -d 2>/dev/null | grep -aiE 'net::ERR|ERR_NAME|ERR_CONNECTION' | tail -4
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -4
echo "RUN OK"
