#!/bin/bash
# live96: taps at device coordinates scaled from the frames (1080/719 = 1.502).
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
echo "--- tap the Lobby tab (image 359,240 -> device 539,360)"
adb shell input tap 539 360; sleep 6
shot "02_lobby_tab"
echo "--- back: should return to quick pairing, not close"
adb shell input keyevent 4; sleep 6
shot "03_back_to_home"
echo "--- scroll to the footer for the branding line"
adb shell input swipe 540 2000 540 400 300; sleep 2
adb shell input swipe 540 2000 540 400 300; sleep 2
adb shell input swipe 540 2000 540 400 300; sleep 3
shot "04_footer"
echo "--- background the app, then return"
adb shell input keyevent 3; sleep 12
adb shell am start -n "$PKG/com.chessimprovement.chessis.online.OnlineLobbyActivity" >/dev/null 2>&1
sleep 6
shot "05_after_background"
echo "--- pid:"; adb shell pidof "$PKG" || echo "no pid"
echo "--- applied:"; adb logcat -d 2>/dev/null | grep -a 'SAC applied' | sed 's/.*SAC //' | sort -u | tail -4
echo "--- probe:"; adb logcat -d 2>/dev/null | grep -a 'SAC ' | sed 's/.*SAC //' | grep -v '^applied' | tail -4
echo "--- crashes:"; adb logcat -d 2>/dev/null | grep -aE "FATAL EXCEPTION|AndroidRuntime: " | head -4
echo "RUN OK"
