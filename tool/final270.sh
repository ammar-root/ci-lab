#!/bin/bash
# final270: why the lobby screen does not come up. Starts it, photographs what is on screen, and
# keeps the crash log. No assertions, just evidence.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha256.txt"
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 0 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
echo "install: $(tail -2 "$OUT/install.log" | tr '\n' ' ')" >> "$OUT/diag.txt"
adb shell pm path "$PKG" >> "$OUT/diag.txt" 2>&1
adb shell dumpsys package "$PKG" 2>/dev/null | grep -c "OnlineLobbyActivity" | sed 's/^/lobby refs in package: /' >> "$OUT/diag.txt"
adb logcat -c
adb shell am start -W -n "$PKG/com.chessimprovement.chessis.MainActivity" >> "$OUT/diag.txt" 2>&1
sleep 20
adb logcat -c
adb shell am start -W -n "$PKG/.online.OnlineLobbyActivity" --es profile ammar-cs --es lang en >> "$OUT/diag.txt" 2>&1
sleep 12
adb exec-out screencap -p > "$OUT/300_after_start.png"
adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$OUT/300_after_start.xml"
adb logcat -d | grep -E "AndroidRuntime|FATAL|OnlineLobby|chessis|LobbyActivity|ActivityTaskManager: START" | tail -120 > "$OUT/301_log.txt"
tail -20 "$OUT/diag.txt"
