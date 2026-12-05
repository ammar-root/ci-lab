#!/bin/bash
# Boots the app under test on the already-running emulator and photographs what is on screen.
# Everything identifying the app comes from the environment, so this file stays generic.
set -x
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}
ACT=${APP_COMPONENT:-}
APK=${APK:-priv/${APK_PATH:-app.apk}}
LBL_SETTINGS=${LBL_SETTINGS:-الإعدادات|Settings}
LBL_ADD=${LBL_ADD:-إضافة حساب|Add account}

{ uname -a; nproc; free -g; ls -l /dev/kvm; adb devices; } > "$OUT/host.txt" 2>&1
cat "$OUT/host.txt"
sha256sum "$APK" > "$OUT/apk_sha256.txt" 2>&1; ls -l "$APK" >> "$OUT/apk_sha256.txt" 2>&1
cat "$OUT/apk_sha256.txt"
adb shell getprop ro.product.cpu.abi > "$OUT/abi.txt" 2>&1
adb shell getprop ro.build.version.release >> "$OUT/abi.txt" 2>&1
adb shell getprop ro.build.version.sdk >> "$OUT/abi.txt" 2>&1
adb shell 'ls -l /system/lib64/libndk_translation.so /system/lib64/arm64 2>&1' > "$OUT/translation.txt" 2>&1
cat "$OUT/abi.txt" "$OUT/translation.txt"

timeout 120 adb wait-for-device
for i in $(seq 1 30); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 5
done
echo "boot_completed=$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" > "$OUT/boot.txt"

shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; adb pull /sdcard/ui.xml "$OUT/$1.xml" >/dev/null 2>&1; }
tap_text() {
  python3 - "$OUT/ui_tmp.xml" "$1" <<'PY'
import re, sys
path, pat = sys.argv[1], sys.argv[2]
xml = open(path, encoding='utf-8', errors='ignore').read()
best = None
for m in re.finditer(r'<node[^>]*>', xml):
    tag = m.group(0)
    t = re.search(r'text="([^"]*)"', tag); d = re.search(r'content-desc="([^"]*)"', tag)
    label = ((t.group(1) if t else '') + ' ' + (d.group(1) if d else '')).strip()
    if re.search(pat, label):
        b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
        if b:
            x1, y1, x2, y2 = map(int, b.groups()); best = ((x1+x2)//2, (y1+y2)//2); break
if best is None:
    print('NOMATCH'); sys.exit(3)
print('%d %d' % best)
PY
}

adb uninstall "$PKG" >/dev/null 2>&1
timeout 300 adb install -r "$APK" > "$OUT/install.log" 2>&1; echo "install_exit=$?" >> "$OUT/install.log"
cat "$OUT/install.log"
adb shell pm path "$PKG" > "$OUT/pm_path.txt" 2>&1
adb shell dumpsys package "$PKG" | grep -E "versionName|versionCode|primaryCpuAbi" > "$OUT/pkg_info.txt" 2>&1
cat "$OUT/pkg_info.txt"

adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > "$OUT/launch.log" 2>&1
sleep 25; shot 01_app_home
# first run does an engine setup on the main thread; input is ignored until it finishes
for w in $(seq 1 20); do
  dump ui_wait
  if ! grep -q "Pick your board style" "$OUT/ui_wait.xml" 2>/dev/null; then
    echo "first-run panel gone after wait $w" >> "$OUT/wait.txt"; break
  fi
  echo "first-run panel still up, wait $w" >> "$OUT/wait.txt"
  sleep 15
done
cat "$OUT/wait.txt" 2>/dev/null
sleep 5; shot 01b_after_engine_setup
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed_home.txt" 2>&1
cat "$OUT/resumed_home.txt"
adb shell ps -A | grep -i "${PKG%%.*}" > "$OUT/ps.txt" 2>&1
adb logcat -d -b crash > "$OUT/crash_home.txt" 2>&1

if [ -n "$ACT" ]; then
  adb shell am start -n "$ACT" > "$OUT/start_online.log" 2>&1
  sleep 15; shot 02_online_screen
  adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed_online.txt" 2>&1
  cat "$OUT/resumed_online.txt"
  adb logcat -d -b crash > "$OUT/crash_online.txt" 2>&1
  adb shell input keyevent 4 >/dev/null 2>&1
  sleep 5
fi

# gesture probe 2: keys work, taps did not; find what opens the drawer
adb shell wm size >> "$OUT/probe2.txt" 2>&1
adb shell wm density >> "$OUT/probe2.txt" 2>&1
adb shell input keyevent 20; adb shell input keyevent 66; sleep 5; shot g1_after_continue
dump g1; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g1.xml" 2>/dev/null | sort -u > "$OUT/g1_labels.txt"
adb shell input keyevent 4; sleep 4; shot g2_after_back
dump g2; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g2.xml" 2>/dev/null | sort -u > "$OUT/g2_labels.txt"
if grep -q "What's your level" "$OUT/g2.xml" 2>/dev/null; then
  adb shell input keyevent 66; sleep 4; shot g3_after_enter
  dump g3; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g3.xml" 2>/dev/null | sort -u > "$OUT/g3_labels.txt"
fi
adb shell input keyevent 82; sleep 4; shot g4_after_menu_key
dump g4; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g4.xml" 2>/dev/null | sort -u > "$OUT/g4_labels.txt"
adb shell input tap 60 1380; sleep 4; shot g5_tap_hamburger
dump g5; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g5.xml" 2>/dev/null | sort -u > "$OUT/g5_labels.txt"
adb shell input tap 40 920; sleep 4; shot g6_tap_scaled
dump g6; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g6.xml" 2>/dev/null | sort -u > "$OUT/g6_labels.txt"
adb shell input swipe 2 1200 900 1200 500; sleep 5; shot g7_swipe
dump g7; grep -oE '(text|content-desc)="[^"]+"' "$OUT/g7.xml" 2>/dev/null | sort -u > "$OUT/g7_labels.txt"
cat "$OUT/probe2.txt" "$OUT/g1_labels.txt" "$OUT/g4_labels.txt" "$OUT/g5_labels.txt" "$OUT/g7_labels.txt"

# input probe: does anything we send reach the app at all?
echo "=== focus ===" >> "$OUT/probe.txt"
adb shell dumpsys window 2>/dev/null | grep -E "mCurrentFocus|mFocusedApp" >> "$OUT/probe.txt" 2>&1
dump probe_before
cp -f "$OUT/probe_before.xml" "$OUT/ui_tmp.xml" 2>/dev/null
tap_text "(?i)^(continue)$" > "$OUT/probe_coords.txt" 2>&1
cat "$OUT/probe_coords.txt"
read -r PX PY < "$OUT/probe_coords.txt" || true
if [ -n "$PX" ]; then
  adb shell input tap "$PX" "$PY"; sleep 4; shot probe_after_tap
  adb shell input swipe "$PX" "$PY" "$PX" "$PY" 150; sleep 4; shot probe_after_taphold
fi
adb shell input keyevent 4; sleep 4; shot probe_after_back
adb shell dumpsys activity activities 2>/dev/null | grep -E "mResumedActivity" >> "$OUT/probe.txt" 2>&1
adb shell input keyevent 20; adb shell input keyevent 66; sleep 4; shot probe_after_dpad
adb shell dumpsys activity activities 2>/dev/null | grep -E "mResumedActivity" >> "$OUT/probe.txt" 2>&1
cat "$OUT/probe.txt"

# first-run screens: tap through anything that blocks the app
for i in 1 2 3 4 5 6; do
  dump ui_onboard
  cp -f "$OUT/ui_onboard.xml" "$OUT/ui_tmp.xml" 2>/dev/null
  grep -oE '(text|content-desc)="[^"]+"' "$OUT/ui_onboard.xml" 2>/dev/null | sort -u > "$OUT/ui_onboard_${i}_labels.txt"
  # 1) the panel's own close button, 2) any continue/ok button, 3) the back key
  tap_text "(?i)^(close|×|x)$" > "$OUT/tap_onboard_${i}_close.txt" 2>&1
  if ! grep -q NOMATCH "$OUT/tap_onboard_${i}_close.txt"; then
    read -r OX OY < "$OUT/tap_onboard_${i}_close.txt" || true
    cat "$OUT/tap_onboard_${i}_close.txt"; adb shell input tap "$OX" "$OY"; sleep 4
  else
    tap_text "(?i)^(continue|next|start|get started|got it|ok|done|skip|allow|while using the app|start playing|let.s go)$" > "$OUT/tap_onboard_$i.txt" 2>&1
    if ! grep -q NOMATCH "$OUT/tap_onboard_$i.txt"; then
      read -r OX OY < "$OUT/tap_onboard_$i.txt" || true
      cat "$OUT/tap_onboard_$i.txt"; adb shell input tap "$OX" "$OY"; sleep 4
    else
      adb shell input keyevent 4; sleep 3
    fi
  fi
  dump ui_probe
  cp -f "$OUT/ui_probe.xml" "$OUT/ui_tmp.xml" 2>/dev/null
  grep -q "Pick your board style" "$OUT/ui_probe.xml" 2>/dev/null || break
done
sleep 2; shot 03a_after_onboarding

# open the drawer: the app's own navigation button first, an edge swipe as fallback
dump ui_home
cp -f "$OUT/ui_home.xml" "$OUT/ui_tmp.xml" 2>/dev/null
grep -oE '(text|content-desc)="[^"]+"' "$OUT/ui_home.xml" 2>/dev/null | sort -u > "$OUT/ui_home_labels.txt"
tap_text "(?i)drawer|navigation|hamburger|open menu|menu" > "$OUT/tap_drawer.txt" 2>&1
cat "$OUT/tap_drawer.txt"
read -r DX DY < "$OUT/tap_drawer.txt" || true
if [ -n "$DX" ]; then
  adb shell input tap "$DX" "$DY"
else
  adb shell input tap 60 150
  sleep 3
  dump ui_after_topleft
  if ! grep -qE 'text="(Settings|الإعدادات|Play|العب)' "$OUT/ui_after_topleft.xml" 2>/dev/null; then
    adb shell input swipe 1 1200 800 1200 500 >/dev/null 2>&1
  fi
fi
sleep 6; shot 03_drawer
dump ui_drawer
cp -f "$OUT/ui_drawer.xml" "$OUT/ui_tmp.xml" 2>/dev/null
tap_text "$LBL_SETTINGS" > "$OUT/tap_settings.txt" 2>&1
cat "$OUT/tap_settings.txt"
read -r X Y < "$OUT/tap_settings.txt" || true
if [ -n "$X" ]; then adb shell input tap "$X" "$Y"; fi
sleep 10; shot 04_settings_top
dump ui_settings
for i in 1 2 3 4 5 6 7 8; do adb shell input swipe 540 1900 540 500 250 >/dev/null 2>&1; sleep 2; done
sleep 3; shot 05_settings_bottom
dump ui_settings_bottom
cp -f "$OUT/ui_settings_bottom.xml" "$OUT/ui_tmp.xml" 2>/dev/null
tap_text "$LBL_ADD" > "$OUT/tap_add_account.txt" 2>&1
cat "$OUT/tap_add_account.txt"
read -r X2 Y2 < "$OUT/tap_add_account.txt" || true
if [ -n "$X2" ]; then adb shell input tap "$X2" "$Y2"; fi
sleep 15; shot 06_after_add_account
adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" > "$OUT/resumed_after_tap.txt" 2>&1
cat "$OUT/resumed_after_tap.txt"
adb logcat -d -b crash > "$OUT/crash_final.txt" 2>&1
adb logcat -d | grep -iE "AndroidRuntime|ndk_translation|FATAL" | tail -200 > "$OUT/logcat_tail.txt" 2>&1
ls -l "$OUT"
