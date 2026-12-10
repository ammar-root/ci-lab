#!/bin/bash
# Downloads the APK the bench installs from the bench-apk release asset, verifies its sha256, and
# puts it where the test script expects it. A missing asset or a mismatch stops the run.
set -eu
PRIV=${1:-priv}
TAG=bench-apk
REPO=${SRC_REPO:?}
TOKEN=${GH_TOKEN:?}
API="https://api.github.com/repos/$REPO"
# The API can be slow or throttled, so the lookup is retried and its body is printed when it fails:
# a run must never fail with a bare "no release" and no evidence.
ID=""
for attempt in 1 2 3 4 5; do
  REL=$(curl -sSL -H "Authorization: Bearer $TOKEN" "$API/releases/tags/$TAG")
  ID=$(echo "$REL" | jq -r '.id // empty' 2>/dev/null)
  [ -n "$ID" ] && break
  echo "release lookup attempt $attempt failed: $(echo "$REL" | head -c 300)"
  sleep 6
done
[ -n "$ID" ] || { echo "FATAL: no release tagged $TAG in $REPO"; exit 1; }
dl() {
  AID=$(curl -sSL -H "Authorization: Bearer $TOKEN" "$API/releases/$ID/assets" \
    | jq -r --arg n "$1" '.[] | select(.name==$n) | .id' | head -1)
  [ -n "$AID" ] || { echo "FATAL: asset $1 missing from release $TAG"; exit 1; }
  curl -sSL -H "Authorization: Bearer $TOKEN" -H "Accept: application/octet-stream" \
    "$API/releases/assets/$AID" -o "$2"
}
OUT="$PRIV/${APK_PATH:?}"
mkdir -p "$(dirname "$OUT")"
dl Chessis-pieces2.apk "$OUT"
dl Chessis-pieces2.apk.sha256 /tmp/expect.sha
echo "--- downloaded apk:"; sha256sum "$OUT"
EXPECT=$(tr -d ' \n\r' < /tmp/expect.sha)
GOT=$(sha256sum "$OUT" | awk '{print $1}')
[ "$EXPECT" = "$GOT" ] || { echo "FATAL: sha mismatch: expected $EXPECT got $GOT"; exit 1; }
echo "apk verified $GOT"
