#!/bin/bash
# final35: the app's own offline (bot) game screen, recorded so the online bar can be copied from the
# app's own resources instead of redrawn. The launcher is killed before every dump: its ANR dialog
# covered the app in the previous run and every dump captured the dialog instead.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { kill_launcher; adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }
dialog_guard() { if grep -qi "isn't responding" "$1.txt" 2>/dev/null; then echo "ANR dialog up, dismissing"; tapf "$1" '^(Wait|انتظار)$'; sleep 2; return 0; fi; return 1; }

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
adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 16
for i in 1 2 3 4 5 6; do
  dump "$OUT/_s.xml"; dialog_guard "$OUT/_s.xml"
  tapf "$OUT/_s.xml" '^(CONTINUE|متابعة)$' && { sleep 4; continue; }
  tapf "$OUT/_s.xml" '^(Intermediate|متوسط)$' && { sleep 4; continue; }
  break
done
adb shell input swipe 3 900 680 900 250; sleep 3
dump "$OUT/40_drawer.xml"; shot "$OUT/40_drawer.png"
tapf "$OUT/40_drawer.xml" '^(Play chess|شطرنج)$' && { sleep 12; dump "$OUT/41_offline.xml"; shot "$OUT/41_offline.png"; }
dialog_guard "$OUT/41_offline.xml"
tapf "$OUT/41_offline.xml" '^(Layla|Diego|Aino|Leni|Nikos|Teo|Easy|Medium)$' && { sleep 6; dump "$OUT/42_picker.xml"; shot "$OUT/42_picker.png"; }
for label in '^(Play as white|Play as black|اللعب)$' '^(Play|Play game|ابدأ|Continue|متابعة|Start)$'; do
  tapf "$OUT/42_picker.xml" "$label" && { sleep 9; break; }
done
dump "$OUT/43_botgame.xml"; shot "$OUT/43_botgame.png"
dialog_guard "$OUT/43_botgame.xml"
tapf "$OUT/43_botgame.xml" '^(more options|more|المزيد)$' && { sleep 4; dump "$OUT/44_menu.xml"; shot "$OUT/44_menu.png"; }
adb shell input keyevent 4; sleep 2
tapf "$OUT/43_botgame.xml" '^(search|analyze|بحث|تحليل)$' && { sleep 6; dump "$OUT/45_search.xml"; shot "$OUT/45_search.png"; }
adb shell input keyevent 4; sleep 2
for n in 1 2 3 4 5 6; do tapf "$OUT/43_botgame.xml" '^(previous move|الحركة السابقة)$' && sleep 1; done
dump "$OUT/46_prev_end.xml"; shot "$OUT/46_prev_end.png"
adb shell "logcat -d | grep -iE 'Chessis|menu|hint|premove'" > "$OUT/log_offline.txt" 2>&1
echo "== files"; ls -l "$OUT"
