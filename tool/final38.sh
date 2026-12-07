#!/bin/bash
# final38: one started bot game in the app itself, read for the online bar: the seven buttons and
# their drawables, their sizes and spacing, the three-dot list, what search does, previous/next at the
# ends. Then the app's own Pro screen through the drawer. Nothing here judges our screens.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }

timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }

kill_launcher
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 18
dump "$OUT/10_home.xml"
for i in 1 2 3 4 5 6; do
  tapf "$OUT/10_home.xml" '^(CONTINUE|متابعة)$' && { sleep 4; dump "$OUT/10_home.xml"; continue; }
  tapf "$OUT/10_home.xml" '^(Intermediate|متوسط)$' && { sleep 4; dump "$OUT/10_home.xml"; continue; }
  break
done
# the drawer, then Play
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/20_drawer.xml"; shot "$OUT/20_drawer.png"
tapf "$OUT/20_drawer.xml" '^(Pro|Chessis Pro|برو)' && { sleep 6; dump "$OUT/21_pro.xml"; shot "$OUT/21_pro.png"; }
grep -iE "member|already|activated|subscri|purchase|restore" "$OUT/21_pro.txt" > "$OUT/pro_screen.txt" 2>/dev/null
adb shell input keyevent 4; sleep 2
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/22_drawer2.xml"
tapf "$OUT/22_drawer2.xml" '^(Play chess|Play|شطرنج)$' && { sleep 12; dump "$OUT/30_play.xml"; shot "$OUT/30_play.png"; }
# accept the bot challenge that is already up
for i in 1 2 3; do
  tapf "$OUT/30_play.xml" '^(ACCEPT CHALLENGE|Accept|قبول)' && { sleep 10; break; }
  tapf "$OUT/30_play.xml" '^(Play as white|Play as black)$' && { sleep 8; }
  dump "$OUT/30_play.xml"
done
dump "$OUT/40_botgame.xml"; shot "$OUT/40_botgame.png"
# the three-dot menu
tapf "$OUT/40_botgame.xml" '^(more options|more|المزيد|More)$' && { sleep 4; dump "$OUT/41_menu.xml"; shot "$OUT/41_menu.png"; }
adb shell input keyevent 4; sleep 2
# search
tapf "$OUT/40_botgame.xml" '^(search|Search|بحث)$' && { sleep 6; dump "$OUT/42_search.xml"; shot "$OUT/42_search.png"; }
adb shell input keyevent 4; sleep 2
# previous at the first move, next at the last
for n in 1 2 3 4 5; do tapf "$OUT/40_botgame.xml" '^(previous move|Previous|السابق)$' && sleep 1; done
dump "$OUT/43_prev_end.xml"; shot "$OUT/43_prev_end.png"
adb shell "logcat -d | grep -iE 'Chessis|premove|hint'" > "$OUT/log_bot.txt" 2>&1
echo "== pro"; cat "$OUT/pro_screen.txt"
echo "== bar nodes"; grep -iE "menu|search|flip|hint|previous|next|more" "$OUT/40_botgame.txt" | head -20
