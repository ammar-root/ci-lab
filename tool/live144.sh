#!/bin/bash
# live144: API 35 second emulator, app launched through its own UI.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-/usr/local/lib/android/sdk}}
export ANDROID_SDK_ROOT="$SDK" ANDROID_HOME="$SDK"
BT="$(ls -d "$SDK"/cmdline-tools/*/bin 2>/dev/null | head -1)"
EMU="$SDK/emulator/emulator"
IMG="system-images;android-35;google_apis;x86_64"
S=emulator-5556
echo "sdk=$SDK tools=$BT emu=$EMU"
ls -d "$SDK"/cmdline-tools 2>/dev/null

yes | "$BT/sdkmanager" --install "$IMG" > "$OUT/sdkinstall.log" 2>&1
echo "sdkmanager exit=$?"; tail -3 "$OUT/sdkinstall.log"
echo no | "$BT/avdmanager" create avd -n api35 -k "$IMG" -d pixel_6 --force > "$OUT/avd.log" 2>&1
echo "avdmanager exit=$?"; tail -3 "$OUT/avd.log"

nohup "$EMU" -avd api35 -port 5556 -cores 4 -memory 4096 -no-window -no-audio \
  -no-boot-anim -no-snapshot -gpu swiftshader_indirect > "$OUT/emu35.log" 2>&1 &
timeout 420 adb -s "$S" wait-for-device || {
  echo "SECOND_EMULATOR_FAILED"; tail -25 "$OUT/emu35.log"; exit 1; }
for i in $(seq 1 72); do
  [ "$(adb -s "$S" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
{
  echo "boot=$(adb -s "$S" shell getprop sys.boot_completed | tr -d '\r')"
  echo "sdk=$(adb -s "$S" shell getprop ro.build.version.sdk | tr -d '\r')"
  adb -s "$S" shell dumpsys webviewupdate 2>/dev/null | grep -iE "Current WebView package|versionName|packageName" | head -6
} | tee "$OUT/image35.txt"

adb -s "$S" shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb -s "$S" uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb -s "$S" install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; tail -3 "$OUT/install.log"; }
adb -s "$S" logcat -c
adb -s "$S" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 22
adb -s "$S" exec-out screencap -p > "$OUT/00_home.png"
adb -s "$S" shell input tap 540 2238; sleep 8
adb -s "$S" exec-out screencap -p > "$OUT/00b_after_tap.png"
adb -s "$S" shell am start -n "$PKG/$PKG.online.OnlineLobbyActivity" --user 0 > "$OUT/amstart.log" 2>&1
sleep 25
adb -s "$S" exec-out screencap -p > "$OUT/01_app_noskin.png"
adb -s "$S" logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (ua|console|loaderror|bare)" "$OUT/logcat.txt" | head -5 | cut -c1-260 | tee "$OUT/console.txt"

adb -s "$S" shell am start -a android.intent.action.VIEW -d "https://lichess.org/" > /dev/null 2>&1
sleep 15; adb -s "$S" exec-out screencap -p > "$OUT/02_chrome_a.png"
adb -s "$S" shell input tap 540 2100; sleep 12
adb -s "$S" shell input tap 540 2100; sleep 12
adb -s "$S" exec-out screencap -p > "$OUT/03_chrome_b.png"
echo "RUN OK"
