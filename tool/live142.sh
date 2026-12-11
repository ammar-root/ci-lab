#!/bin/bash
# live142: switch the emulator's WebView provider to Chrome, then show the lobby with no skin.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
timeout 180 adb wait-for-device
for i in $(seq 1 60); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root > /dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
{
  echo "== before =="
  adb shell cmd webviewupdate getCurrentWebViewPackage
  echo "== valid providers =="
  adb shell cmd webviewupdate getValidWebViewPackages
  echo "== try chrome =="
  adb shell cmd webviewupdate set-webview-implementation com.android.chrome
  sleep 4
  echo "== after =="
  adb shell cmd webviewupdate getCurrentWebViewPackage
} > "$OUT/webview.txt" 2>&1
cat "$OUT/webview.txt"
adb uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 18
adb shell input tap 540 2238; sleep 6
adb shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" > "$OUT/amstart.log" 2>&1
sleep 22
shot "01_app_noskin"
adb logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (ua|console|loaderror|bare)" "$OUT/logcat.txt" | head -6 | cut -c1-300 | tee "$OUT/console.txt"
echo "RUN OK"
