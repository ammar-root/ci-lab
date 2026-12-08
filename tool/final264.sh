#!/bin/bash
# final264: the still streak badge at five day counts, plus one Arabic. Launch hardened after
# run 48090749120 came back as the launcher's long-press menu with empty dumps.
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
D="$(dirname "$0")"
sha256sum "$APK" > "$OUT/apk_sha256.txt"
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml > "$1"; python3 "$D/ui_texts.py" "$1" > "$1.txt" 2>/dev/null; }
pair() { adb exec-out screencap -p > "$1.png"; dump "$1.xml"; }
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 mCurrentFocus | sed 's/^ *//' ; }
clean() {
  local i
  for i in 1 2 3; do adb shell input keyevent KEYCODE_BACK; sleep 1; done
  adb shell am force-stop "$PKG"; sleep 2
  adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1; sleep 8
  echo "after launcher: $(focus)" >> "$OUT/focus.txt"
  # clear the level sheet if it appears
  for i in $(seq 1 6); do
    pair "$OUT/00_clear"
    tapf "$OUT/00_clear.xml" 'Close' >/dev/null 2>&1 || tapf "$OUT/00_clear.xml" 'إغلاق' >/dev/null 2>&1 || break
    sleep 4
  done
}
stage() {
  local days=$1 prof=$2 lang=$3 tag=$4
  adb shell am force-stop "$PKG"; sleep 2
  adb shell am start -n "$PKG/com.chessimprovement.chessis.MainActivity" >/dev/null 2>&1; sleep 7
  adb shell am start -n "$PKG/.online.OnlineLobbyActivity" --es profile "$prof" --es lang "$lang" --es streak "$days" >> "$OUT/focus.txt" 2>&1
  sleep 12
  echo "badge $days ($lang): $(focus)" >> "$OUT/focus.txt"
  pair "$OUT/${tag}_badge_${days}"
  adb shell input swipe 540 1700 540 900 400; sleep 3
  pair "$OUT/${tag}_badge_${days}_b"
}
clean
for d in 3 20 100 400 1000; do stage $d ammar-cs en 280; done
stage 400 hamouuth ar 281
cat "$OUT/focus.txt"
