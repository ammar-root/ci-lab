#!/bin/bash
# final171: what the two controls at the top of the play screen open. The hamburger opens the
# drawer with the app's own destinations; the three-dot opens the game's own list. Both are
# photographed open with their full lists dumped.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell svc power stayon true >/dev/null 2>&1
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
adb logcat -c
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1
sleep 20
adb shell am start -n "$PKG/.online.OnlineGameActivity" --es preview 1 --es color white > "$OUT/launch.log" 2>&1
sleep 10
echo "== the play screen"
pair "$OUT/50_play"
echo "== the hamburger, and the drawer it opens"
tapf "$OUT/50_play.xml" 'Open menu' && sleep 3
pair "$OUT/51_drawer"
cat "$OUT/51_drawer.xml.txt"
echo "== closed by tapping outside it"
adb shell input tap 980 300
sleep 2
pair "$OUT/52_drawerclosed"
echo "== the three-dot, and the list it opens"
tapf "$OUT/52_drawerclosed.xml" 'More options' && sleep 3
pair "$OUT/53_menu"
cat "$OUT/53_menu.xml.txt"
echo "== and closed again"
tapf "$OUT/53_menu.xml" 'More options' && sleep 2
pair "$OUT/54_menuclosed"
md5sum "$OUT"/5*.png | sed "s#$OUT/##"
adb logcat -d -s ChessisOnlineGame:V '*:S' | grep -E "drawer|menu sheet" | tail -10 > "$OUT/60_log.txt" 2>&1
cat "$OUT/60_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
