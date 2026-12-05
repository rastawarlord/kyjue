#!/bin/bash
# Builds the macOS app and copies it to a numbered, dated folder for review.
# Output goes outside the repo so builds are never committed.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${KYJUE_BUILDS:-$HOME/Documents/kyjue-builds}"
export PATH="/opt/local/bin:$PATH"

cd "$REPO"
xcodegen generate >/dev/null
xcodebuild -project Kyjue.xcodeproj -scheme KyjueMac -destination 'generic/platform=macOS' build > "$OUT.build.log" 2>&1 || {
  echo "Build failed. See $OUT.build.log"; grep -E "error:" "$OUT.build.log" | sort -u | head -20; exit 1; }

APP_DIR=$(xcodebuild -project Kyjue.xcodeproj -scheme KyjueMac -destination 'generic/platform=macOS' -showBuildSettings 2>/dev/null | awk -F' = ' '/ TARGET_BUILD_DIR /{d=$2} /FULL_PRODUCT_NAME /{n=$2} END{print d"/"n}')

mkdir -p "$OUT"
N=$(( $(find "$OUT" -maxdepth 1 -name "build-*" 2>/dev/null | wc -l) + 1 ))
DEST="$OUT/build-$(printf %03d "$N")-$(date +%Y%m%d-%H%M)"
mkdir -p "$DEST"
ditto "$APP_DIR" "$DEST/Kyjue.app"
echo "$DEST/Kyjue.app"
