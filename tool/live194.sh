#!/bin/bash
# Disposable Android guest network check only. No Sacrifice, no OAuth, no sign-in.
OUT="$PWD/out"; mkdir -p "$OUT"
FAIL=0
fail() { echo "$*" | tee -a "$OUT/failures.txt"; FAIL=1; }
dump_ui() {
  local p="/sdcard/sac-$(basename "$1")"
  rm -f "$1"
  for j in 1 2 3; do
    adb shell rm -f "$p" && timeout 10 adb shell uiautomator dump "$p" && adb shell cat "$p" > "$1" && grep -q '<hierarchy' "$1" && return 0
    sleep 2
  done
  return 1
}
texts() { python3 - "$1" > "$1.txt" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if (t or d) and b:
        print('%s%s | [%s,%s][%s,%s]' % (t, (' / ' + d) if d else '', b.group(1), b.group(2), b.group(3), b.group(4)))
PY
}
tap_match() {
  local coords
  coords=$(python3 - "$1" "$2" <<'PY'
import re, sys
x = open(sys.argv[1], encoding='utf-8', errors='replace').read()
for m in re.finditer(r'<node[^>]*>', x):
    tag = m.group(0)
    t = (re.search(r'text="([^"]*)"', tag).group(1) if re.search(r'text="([^"]*)"', tag) else '')
    d = (re.search(r'content-desc="([^"]*)"', tag).group(1) if re.search(r'content-desc="([^"]*)"', tag) else '')
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', tag)
    if not b: continue
    for v in (t, d):
        if v and re.search(sys.argv[2], v.strip(), re.IGNORECASE):
            a, bb, c, dd = map(int, b.groups())
            print((a + c) // 2, (bb + dd) // 2); sys.exit(0)
PY
)
  [ -n "$coords" ] || { echo "no view for /$2/"; return 1; }
  echo "tap $coords for /$2/"; adb shell input tap $coords
}
focus() { adb shell dumpsys window 2>/dev/null | grep -m1 -E "mCurrentFocus|mFocusedApp" | tr -d '\r'; }
timeout 180 adb wait-for-device || exit 1
for i in $(seq 1 40); do [ "$(adb shell getprop sys.boot_completed | tr -d '\r')" = 1 ] && break; sleep 4; done
adb shell settings put global hide_error_dialogs 0
adb shell 'command -v curl; command -v wget' > "$OUT/guest_clients.txt"
if grep -q '/curl$' "$OUT/guest_clients.txt"; then
  for site in example.com lichess.org; do
    adb shell curl -L --max-time 18 -sS -o /data/local/tmp/net-body.txt -w '%{http_code} %{size_download}' "https://$site/" > "$OUT/curl_$site.txt" 2>&1
  done
fi
# Initialize Chrome on this disposable bench without a Google account.
adb shell am start -W -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p com.android.chrome > "$OUT/chrome_setup_launch.log" 2>&1
ready=0
for i in $(seq 1 9); do
  focus > "$OUT/focus_chrome_setup.txt"
  if dump_ui "$OUT/chrome_setup.xml"; then
    if grep -qiE 'com\.android\.chrome:id/(search_box_text|url_bar)' "$OUT/chrome_setup.xml"; then
      ready=1; break
    fi
    if grep -q 'Pixel Launcher' "$OUT/chrome_setup.xml"; then
      tap_match "$OUT/chrome_setup.xml" '^Close app$' || true
    elif grep -qi 'Use without an account' "$OUT/chrome_setup.xml"; then
      tap_match "$OUT/chrome_setup.xml" '^Use without an account$' || true
    elif grep -qiE 'No thanks|Don.t turn on' "$OUT/chrome_setup.xml"; then
      tap_match "$OUT/chrome_setup.xml" '^(No thanks|Don.t turn on)$' || true
    fi
  fi
  sleep 3
done
printf 'chrome_guest_preflight=%s\n' "$ready" > "$OUT/preflight.txt"

for site in example.com lichess.org; do
  adb shell am start -W -a android.intent.action.VIEW -d "https://$site/" -p com.android.chrome > "$OUT/launch_$site.txt" 2>&1
  sleep 10
  adb exec-out screencap -p > "$OUT/page_$site.png"
  for n in 1 2 3; do
    if dump_ui "$OUT/page_$site.xml"; then
      texts "$OUT/page_$site.xml"
      if grep -qiE 'Example Domain|Lichess|ERR_|not be reached' "$OUT/page_$site.xml.txt"; then break; fi
    fi
    sleep 3
  done
  adb exec-out screencap -p > "$OUT/page_end_$site.png"
done
