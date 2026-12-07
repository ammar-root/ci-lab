#!/bin/bash
# final80: preview79 - the sheet watcher now walks every window, and the row carries its flag.
# Opens the app's own screen, walks the app's own taps into a game, then lets the bridge set the
# app's own mode and put a Lichess move on the app's own board.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
HOST=com.chessimprovement.chessis.online.OnlineGameActivity
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
kill_launcher() { adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
shot_now() { adb exec-out screencap -p > "$1"; }
pair() { shot_now "$1.png"; dump "$1.xml"; }
tapf() { local c; c=$(python3 "$D/ui_tap.py" "$1" "$2"); [ -n "$c" ] || { echo "no view for /$2/"; return 1; }; echo "tap $c for /$2/"; adb shell input tap $c; }
shot() { kill_launcher; sleep 1; adb exec-out screencap -p > "$1"; }

adb start-server >/dev/null 2>&1
for i in $(seq 1 20); do adb devices | grep -q device && break; sleep 5; done
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break; sleep 5; done
adb root >/dev/null 2>&1; sleep 3
adb shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
adb shell settings put global window_animation_scale 0 >/dev/null 2>&1
kill_launcher
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1
grep -q Success "$OUT/install.log" || { cat "$OUT/install.log"; exit 1; }
# the no-game test: the board is used as a board, and no game is ever started
# the app's own engine choice, written before the first launch so nothing is fetched:
# the bundled engine, by the app's own key names and its own label for that engine
cat > /tmp/engine_prefs.xml <<'X'
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="manual_oex_engine_path">lib_sf18.so</string>
    <string name="manual_oex_engine_name">Stockfish 18 (in-built)</string>
</map>
X
UID_APP=$(adb shell stat -c '%u' /data/data/$PKG 2>/dev/null | tr -d '\r')
GID_APP=$(adb shell stat -c '%g' /data/data/$PKG 2>/dev/null | tr -d '\r')
echo "app uid:gid $UID_APP:$GID_APP"
adb push /tmp/engine_prefs.xml /data/local/tmp/engine_prefs.xml > /dev/null 2>&1
adb shell "mkdir -p /data/data/$PKG/shared_prefs && cp /data/local/tmp/engine_prefs.xml /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && chown $UID_APP:$GID_APP /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && chmod 660 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && restorecon -R /data/data/$PKG/shared_prefs 2>/dev/null; ls -lZ /data/data/$PKG/shared_prefs" 2>&1 | tee "$OUT/prefs_seeded.txt"
# what the app brings with it, before it runs: the private data dir exists right after install,
# the external one is only created at first launch, so the private one is the honest "before"
adb shell du -sk /data/data/$PKG 2>/dev/null | tee "$OUT/datasize_before.txt"
adb shell du -sk /sdcard/Android/data/$PKG 2>/dev/null | tee "$OUT/size_before.txt"
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
# the host itself watches for 105s, closing each sheet the moment its title appears; the script
# waits past that window and then looks, so a sheet on screen here means the host missed it
sleep 100
# the host closes the first-run sheets itself; the script only looks and never taps
pair "$OUT/20_board"
grep -o 'resource-id="[^"]*"' "$OUT/20_board.xml" | sort -u > "$OUT/20_ids.txt"
# and what it fetched for itself once it ran
adb shell du -sk /sdcard/Android/data/$PKG 2>/dev/null | tee "$OUT/size_after.txt"
adb shell ls -l /sdcard/Android/data/$PKG/files 2>/dev/null | tee "$OUT/files_after.txt"
adb shell du -sk /data/data/$PKG 2>/dev/null | tee "$OUT/datasize_after.txt"
adb shell ls -l /data/data/$PKG/files 2>/dev/null | tee "$OUT/private_files_after.txt"
# the engine directory itself: which networks the first launch actually fetched, and how big
adb shell ls -l /data/data/$PKG/files/engine 2>/dev/null | tee "$OUT/engine_files_after.txt"
adb shell du -sk /data/data/$PKG/files/engine 2>/dev/null | tee "$OUT/engine_dir_size.txt"
# every preference the app wrote, so the engine choice key is read rather than guessed
adb shell ls -l /data/data/$PKG/shared_prefs 2>/dev/null | tee "$OUT/prefs_list.txt"
for f in $(adb shell ls /data/data/$PKG/shared_prefs 2>/dev/null | tr -d '\r'); do
  echo "== $f"; adb shell cat "/data/data/$PKG/shared_prefs/$f" 2>/dev/null
done | tee "$OUT/prefs_dump.txt"
sleep 25
pair "$OUT/41_later"

# ---- the app's own engine settings: tap "Keep current engine" and read the prefs around it
prefs_dump() { for f in $(adb shell ls /data/data/$PKG/shared_prefs 2>/dev/null | tr -d '\r'); do echo "== $f"; adb shell cat "/data/data/$PKG/shared_prefs/$f" 2>/dev/null; done; }
echo "== prefs before the tap"; prefs_dump | tee "$OUT/prefs_before_tap.txt" > /dev/null
# open the app's own drawer by TAPPING the hamburger in its bottom bar: a swipe from the screen
# edge is the system back gesture and raised the app's "Exit the App?" dialog in the last run
adb shell input tap 90 2196 >/dev/null 2>&1; sleep 2
pair "$OUT/30_drawer"
tapf "$OUT/30_drawer.xml" "Settings" >/dev/null 2>&1 || echo "no Settings entry"
sleep 3; pair "$OUT/31_settings"
tapf "$OUT/31_settings.xml" "(?i)engine" >/dev/null 2>&1 || echo "no Engine entry on the settings screen"
sleep 3; pair "$OUT/32_engine"
tapf "$OUT/32_engine.xml" "(?i)choose engine" >/dev/null 2>&1 || echo "no Choose engine control"
sleep 3; pair "$OUT/32b_choose"
tapf "$OUT/32b_choose.xml" "(?i)stockfish 13" >/dev/null 2>&1 || echo "no Stockfish 13 entry in the dialog"
sleep 3; pair "$OUT/33_after_tap"
echo "== prefs after the tap"; prefs_dump | tee "$OUT/prefs_after_tap.txt" > /dev/null
echo "== engine dir after the tap"; adb shell ls -l /data/data/$PKG/files/engine 2>/dev/null | tee "$OUT/engine_files_after_tap.txt"
adb shell du -sk /data/data/$PKG 2>/dev/null | tee "$OUT/datasize_after_tap.txt"

# ---- cold start with the app's own engine choice already in place
adb pull /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml "$OUT/prefs_chosen.xml" > /dev/null 2>&1
echo "== the app's own prefs after choosing its no-download engine"; cat "$OUT/prefs_chosen.xml" | tee "$OUT/prefs_chosen_read.txt" | head -40
adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install2.log" 2>&1
grep -q Success "$OUT/install2.log" || { cat "$OUT/install2.log"; exit 1; }
UID2=$(adb shell stat -c '%u' /data/data/$PKG 2>/dev/null | tr -d '\r')
GID2=$(adb shell stat -c '%g' /data/data/$PKG 2>/dev/null | tr -d '\r')
adb push "$OUT/prefs_chosen.xml" /data/local/tmp/chosen.xml > /dev/null 2>&1
adb shell "mkdir -p /data/data/$PKG/shared_prefs && cp /data/local/tmp/chosen.xml /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && chown $UID2:$GID2 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && chmod 660 /data/data/$PKG/shared_prefs/com.chessimprovement.chessis_preferences.xml && restorecon -R /data/data/$PKG/shared_prefs 2>/dev/null; ls -lZ /data/data/$PKG/shared_prefs" 2>&1 | tee "$OUT/prefs_seeded2.txt"
adb shell du -sk /data/data/$PKG 2>/dev/null | tee "$OUT/datasize_before2.txt"
adb shell am start -n "$PKG/$HOST" --ez host true --ez nogame true >/dev/null 2>&1
# the app opens its drawer twice on a first launch, the second time about 90 seconds after the
# first, so the cold-start frame is taken after both: 140 seconds, then again at 180
sleep 140
pair "$OUT/50_coldstart"
sleep 40
pair "$OUT/51_coldstart_late"
adb shell du -sk /data/data/$PKG 2>/dev/null | tee "$OUT/datasize_after2.txt"
adb shell ls -l /data/data/$PKG/files/engine 2>/dev/null | tee "$OUT/engine_files_cold.txt"
adb shell du -sk /data/data/$PKG/files/engine 2>/dev/null | tee "$OUT/engine_dir_cold.txt"
for f in $(adb shell ls /data/data/$PKG/shared_prefs 2>/dev/null | tr -d '\r'); do echo "== $f"; adb shell cat "/data/data/$PKG/shared_prefs/$f" 2>/dev/null; done | tee "$OUT/prefs_cold_after.txt" > /dev/null
grep -iE "manual_oex|sf19_download|sf19_auto" "$OUT/prefs_cold_after.txt" | tee "$OUT/prefs_cold_engine_keys.txt"
adb pull /sdcard/Android/data/$PKG/files/engine.trace "$OUT/engine.trace" > "$OUT/pull_trace.log" 2>&1
gzip -9 -f "$OUT/engine.trace" 2>/dev/null
echo "== bridge log"
adb logcat -d -s ChessisOnline:V '*:S' | tail -400
echo "== crash"
adb logcat -d | grep -E "FATAL|AndroidRuntime.*chessis" | head -20
cat "$OUT/41_later.xml.txt"
