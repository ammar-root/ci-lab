#!/bin/bash
# final164: the play screen's two strips, as he asked. The first carries the three "While playing"
# switches, the chat and the board flip; the second carries the evaluation control and the two move
# steps. The capsule now sits above the gesture bar, every cell the same 24 icon, and the three-dot
# menu has moved to the app bar. Each control is tapped and photographed.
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
echo "== the play screen with both strips"
pair "$OUT/50_play"
cat "$OUT/50_play.xml.txt"
echo "== the chat opens"
tapf "$OUT/50_play.xml" 'chat' && sleep 4
pair "$OUT/51_chat"
cat "$OUT/51_chat.xml.txt" | head -8
echo "== and closes on the same button"
tapf "$OUT/51_chat.xml" 'chat' && sleep 3
pair "$OUT/52_chatclosed"
echo "== the evaluation switch in the first strip"
tapf "$OUT/52_chatclosed.xml" 'show evaluation bar' && sleep 5
pair "$OUT/53_evalswitch"
cat "$OUT/53_evalswitch.xml.txt" | tail -8
echo "== the flip in the first strip"
tapf "$OUT/53_evalswitch.xml" 'flip board' && sleep 3
pair "$OUT/54_flip"
echo "== the two move steps in the second strip"
tapf "$OUT/54_flip.xml" 'next move' && sleep 2
pair "$OUT/55_next"
tapf "$OUT/55_next.xml" 'previous move' && sleep 2
pair "$OUT/56_prev"
echo "== the three-dot on the app bar"
tapf "$OUT/56_prev.xml" 'More options' && sleep 3
pair "$OUT/57_menu"
cat "$OUT/57_menu.xml.txt"
echo "== where the strips sit"
grep -E '^(pre-move|show evaluation bar|no assistance|chat|flip board|evaluation bar|previous move|next move|More options)' "$OUT/50_play.xml.txt"
adb logcat -d -s ChessisOnlineGame:V GameEvalBar:V '*:S' | tail -25 > "$OUT/60_log.txt" 2>&1
cat "$OUT/60_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/61_crash.txt" 2>&1
cat "$OUT/61_crash.txt"
echo "== done"
