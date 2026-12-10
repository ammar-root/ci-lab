#!/bin/bash
# live92: the WebView's own history and its life in the background. Signed out.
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
sleep 12
shot "01_home"
echo "--- tap the Lobby tab"
adb shell input tap 539 360; sleep 5
shot "02_lobby_tab"
echo "--- back once: should return to quick pairing, not close"
adb shell input keyevent 4; sleep 4
shot "03_back_to_home"
echo "--- open a tournament row"
adb shell input tap 376 1735; sleep 7
shot "04_tournament"
echo "--- back once: should return to the page it came from"
adb shell input keyevent 4; sleep 4
shot "05_back_from_tournament"
echo "--- background the app for 12s, then bring it back"
adb shell input keyevent 3; sleep 12
shot "06_launcher_while_backgrounded"
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 6
shot "07_after_background"
echo "--- pid still alive:"; adb shell pidof "$PKG" || echo "no pid"
echo "--- webview errors:"; adb logcat -d 2>/dev/null | grep -aiE 'net::ERR|ERR_NAME|ERR_CONNECTION|challenge-platform|cloudflare' | tail -6
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -6
echo "RUN OK"
