#!/bin/bash
# final165: every control on the two strips, in an order that keeps the chat last so it cannot
# swallow the taps: the evaluation switch, the flip, both move steps, the app-bar menu, then the
# chat and its own close button, and one strip button tapped while the chat is open.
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
echo "== the evaluation switch in the first strip"
tapf "$OUT/50_play.xml" 'show evaluation bar' && sleep 5
pair "$OUT/51_evalswitch"
echo "== the flip in the first strip"
tapf "$OUT/51_evalswitch.xml" 'flip board' && sleep 3
pair "$OUT/52_flip"
echo "== the move steps in the second strip"
tapf "$OUT/52_flip.xml" 'next move' && sleep 2
pair "$OUT/53_next"
tapf "$OUT/53_next.xml" 'previous move' && sleep 2
pair "$OUT/54_prev"
echo "== the app bar's three-dot"
tapf "$OUT/54_prev.xml" 'More options' && sleep 3
pair "$OUT/55_menu"
cat "$OUT/55_menu.xml.txt"
tapf "$OUT/55_menu.xml" 'More options' && sleep 2
echo "== the chat, and a strip button while it is open"
tapf "$OUT/54_prev.xml" 'chat' && sleep 4
pair "$OUT/56_chat"
cat "$OUT/56_chat.xml.txt" | head -6
tapf "$OUT/56_chat.xml" 'flip board' && sleep 3
pair "$OUT/57_flipwithchat"
echo "== and its own close button"
tapf "$OUT/57_flipwithchat.xml" 'close chat' && sleep 3
pair "$OUT/58_chatclosed"
grep -c 'Say something' "$OUT/58_chatclosed.xml.txt" 2>/dev/null
echo "== every frame's hash"
md5sum "$OUT"/5*.png | sed "s#$OUT/##"
adb logcat -d -s ChessisOnlineGame:V GameEvalBar:V '*:S' | tail -25 > "$OUT/60_log.txt" 2>&1
cat "$OUT/60_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
