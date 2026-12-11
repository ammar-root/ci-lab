#!/bin/bash
# live149: which drawer row opens our Online activity on API 35.
set -u
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-/usr/local/lib/android/sdk}}
export ANDROID_SDK_ROOT="$SDK" ANDROID_HOME="$SDK"
BT="$(ls -d "$SDK"/cmdline-tools/*/bin 2>/dev/null | head -1)"
EMU="$SDK/emulator/emulator"
IMG="system-images;android-35;google_apis;x86_64"
S=emulator-5556
shot() { adb -s "$S" exec-out screencap -p > "$OUT/$1.png"; }

yes | "$BT/sdkmanager" --install "$IMG" > "$OUT/sdkinstall.log" 2>&1
echo no | "$BT/avdmanager" create avd -n api35 -k "$IMG" -d pixel_6 --force > "$OUT/avd.log" 2>&1
nohup "$EMU" -avd api35 -port 5556 -cores 4 -memory 4096 -no-window -no-audio \
  -no-boot-anim -no-snapshot -gpu swiftshader_indirect > "$OUT/emu35.log" 2>&1 &
timeout 420 adb -s "$S" wait-for-device || { echo "SECOND_EMULATOR_FAILED"; tail -20 "$OUT/emu35.log"; exit 1; }
for i in $(seq 1 72); do
  [ "$(adb -s "$S" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb -s "$S" shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb -s "$S" uninstall "$PKG" >/dev/null 2>&1
sha256sum "$APK" | tee "$OUT/apk_sha.txt"
for i in $(seq 1 4); do timeout 300 adb -s "$S" install -r "$APK" > "$OUT/install.log" 2>&1; grep -q Success "$OUT/install.log" && break; sleep 15; done
grep -q Success "$OUT/install.log" || { echo "INSTALL FAILED"; exit 1; }
adb -s "$S" logcat -c
adb -s "$S" shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
sleep 20; shot "s1_launch"
adb -s "$S" shell input tap 540 2235; sleep 4
adb -s "$S" shell input tap 952 768; sleep 3
adb -s "$S" shell input keyevent 4; sleep 4; shot "s2_drawer"
adb -s "$S" logcat -c
adb -s "$S" shell input tap 600 2096; sleep 9; shot "s3_online_row"
echo "online_row_activity_lines=$(adb -s "$S" logcat -d | grep -c ChessisOnlineLobby)"
adb -s "$S" shell input keyevent 4; sleep 3
adb -s "$S" shell input keyevent 4; sleep 3; shot "s4_after_backs"
adb -s "$S" logcat -c
adb -s "$S" shell input tap 600 2260; sleep 9; shot "s5_livechess_row"
echo "livechess_row_activity_lines=$(adb -s "$S" logcat -d | grep -c ChessisOnlineLobby)"
adb -s "$S" exec-out screencap -p > "$OUT/s6_last.png"
adb -s "$S" logcat -d -v brief > "$OUT/logcat.txt" 2>/dev/null
grep -E "SAC (ua|console|bare|GEOM|LOBBY)" "$OUT/logcat.txt" | head -6 | cut -c1-240 | tee "$OUT/console.txt"
echo "RUN OK"
