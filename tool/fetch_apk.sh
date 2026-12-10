#!/bin/bash
# Downloads the APK the bench installs from the bench-apk release asset, verifies its sha256, and
# puts it where the test script expects it. A missing asset or a mismatch stops the run.
set -eu
PRIV=${1:-priv}
TAG=bench-apk
REPO=${SRC_REPO:?}
TOKEN=${GH_TOKEN:?}
API="https://api.github.com/repos/$REPO"
REL=$(curl -sSL -H "Authorization: Bearer $TOKEN" "$API/releases/tags/$TAG")
ID=$(echo "$REL" | jq -r '.id // empty')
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
