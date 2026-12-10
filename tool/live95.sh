#!/bin/bash
# live95: same as live94, but waits for the package service before installing (the emulator
# sometimes reports boot_completed before cmd package answers).
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
echo "--- waiting for the package service"
for i in $(seq 1 30); do
  if adb shell cmd package list packages 2>/dev/null | grep -q android; then echo "package service up after $i"; break; fi
  sleep 4
done
adb uninstall "$PKG" >/dev/null 2>&1
echo "--- apk under test:"; sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do
  timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
  grep -q Success "$OUT/install.log" && break
  echo "install attempt $i failed:"; tail -3 "$OUT/install.log"; sleep 15
done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; cat "$OUT/install.log"; exit 1; }
adb logcat -c; adb logcat -b crash -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 16
shot "01_home"
adb shell input swipe 540 1500 540 900 400; sleep 3
shot "02_home_scrolled"
adb shell input swipe 540 700 540 1700 400; sleep 2
adb shell input swipe 540 700 540 1700 400; sleep 2
adb shell input tap 580 250; sleep 9
shot "03_login_page"
adb shell input keyevent 4; sleep 5
shot "04_back_from_login"
adb shell input tap 539 360; sleep 5
shot "05_lobby_tab"
adb shell input keyevent 4; sleep 5
shot "06_back_from_lobby"
adb shell input keyevent 3; sleep 12
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 5
shot "07_after_background"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "--- probe:"; adb logcat -d 2>/dev/null | grep -a 'SAC ' | sed 's/.*SAC //' | grep -v '^applied' | tail -6
echo "--- applied:"; adb logcat -d 2>/dev/null | grep -a 'SAC applied' | sed 's/.*SAC //' | sort -u | tail -4
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -4
echo "RUN OK"
