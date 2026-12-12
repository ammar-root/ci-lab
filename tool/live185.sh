#!/bin/bash
# Draw a custom mark in the engine-free sample editor and verify it reopens.
set -e
OUT="$PWD/out"; mkdir -p "$OUT"
PKG=${APP_PACKAGE:?}; APK=priv/${APK_PATH:?}
sha256sum "$APK" > "$OUT/apk_sha.txt"
timeout 180 adb wait-for-device
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
adb uninstall "$PKG" || true
timeout 160 adb install -r "$APK" > "$OUT/install.log"
adb shell wm size 390x844
adb shell wm density 160
trap 'adb shell wm size reset; adb shell wm density reset' EXIT
launch() { timeout 40 adb shell am start -W -n "$PKG/$PKG.online.HintStyleEditorActivity"; sleep 5; }
launch > "$OUT/launch.txt"
adb exec-out screencap -p > "$OUT/01_editor.png"
adb shell uiautomator dump /sdcard/sac-editor.xml
adb shell cat /sdcard/sac-editor.xml > "$OUT/editor.xml"
read -r X Y W H SX SY < <(python3 - "$OUT/editor.xml" <<'PY'
import re, sys, xml.etree.ElementTree as ET
nodes=list(ET.parse(sys.argv[1]).iter('node'))
def coords(attr, value):
    n=next(n for n in nodes if n.get(attr)==value)
    return [int(x) for x in re.findall(r'\d+',n.get('bounds'))]
x,y,r,b=coords('content-desc','Freehand hint drawing area'); a,c,d,e=coords('text','Save style')
print(x,y,r-x,b-y,(a+d)//2,(c+e)//2)
PY
)
# The drawing-area guides supply two anchors. Draw a zigzag between them.
P0=$((X+24*W/100)); P1=$((X+37*W/100)); P2=$((X+48*W/100)); P3=$((X+60*W/100)); P4=$((X+76*W/100))
MID=$((Y+47*H/100)); HI=$((Y+21*H/100)); LO=$((Y+73*H/100))
adb shell input swipe "$P0" "$MID" "$P1" "$HI" 250
adb shell input swipe "$P1" "$HI" "$P2" "$LO" 250
adb shell input swipe "$P2" "$LO" "$P3" "$HI" 250
adb shell input swipe "$P3" "$HI" "$P4" "$MID" 250
adb shell input tap "$SX" "$SY"; sleep 3
adb exec-out screencap -p > "$OUT/02_saved.png"
adb shell am force-stop "$PKG"
launch > "$OUT/reopen.txt"
adb exec-out screencap -p > "$OUT/03_reopened.png"
