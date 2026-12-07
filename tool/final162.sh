#!/bin/bash
# final162: the play screen corrected against the Lichess source. The move list is one line across
# the top (game_layout.dart's inline list, height 40, 5 left padding), the board is centred between
# the two flex-weighted player tables (12 horizontal padding each, clock flex 3 on the outside at
# radius 5 and 26 digits), and the bottom strip is bottom_bar.dart's 48-high capsule with 48-wide
# cells and 24 icons. Previous and next move have moved into the three-dot list, because nine cells
# do not fit a 48-high capsule.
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
cat "$OUT/launch.log"
sleep 10
echo "== the play screen"
pair "$OUT/50_play"
cat "$OUT/50_play.xml.txt"
echo "== the evaluation control"
tapf "$OUT/50_play.xml" 'evaluation bar' && sleep 6
pair "$OUT/51_eval"
cat "$OUT/51_eval.xml.txt"
echo "== the chat"
tapf "$OUT/51_eval.xml" 'chat' && sleep 4
pair "$OUT/52_chat"
cat "$OUT/52_chat.xml.txt"
echo "== the chat closes on its own button"
tapf "$OUT/52_chat.xml" 'chat' && sleep 3
pair "$OUT/53_chatclosed"
echo "== the three-dot list, with previous and next move in it"
tapf "$OUT/53_chatclosed.xml" 'More options' && sleep 4
pair "$OUT/54_menu"
cat "$OUT/54_menu.xml.txt"
echo "== geometry: where the move line, the board and the strip sit"
grep -m1 -E '^[0-9]+\. ' "$OUT/50_play.xml.txt" | head -2
grep -m1 -E '^e2, ' "$OUT/50_play.xml.txt"
grep -m1 -E '^(Open menu|evaluation bar|More options)' "$OUT/50_play.xml.txt"
adb logcat -d -s GameEvalBar:V EngineFeed:V ChessisOnlineGame:V '*:S' | tail -25 > "$OUT/55_log.txt" 2>&1
cat "$OUT/55_log.txt"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -5 > "$OUT/56_crash.txt" 2>&1
cat "$OUT/56_crash.txt"
echo "== done"
