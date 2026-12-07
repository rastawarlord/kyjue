#!/bin/bash
# Builds the macOS app and copies it to a numbered, dated folder for review.
# Output goes outside the repo so builds are never committed.
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${KYJUE_BUILDS:-$HOME/Documents/kyjue-builds}"
export PATH="/opt/local/bin:$PATH"

cd "$REPO"
# Stop the build if the admin panel's security rules have been removed from the source.
python3 "$REPO/scripts/check_admin_security.py" || { echo "Build stopped: admin security check failed."; exit 1; }
xcodegen generate >/dev/null
# Clean first, so a test bundle built without code signing is never copied into the app.
xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'generic/platform=macOS' clean >/dev/null 2>&1 || true
xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'generic/platform=macOS' build > "$OUT.build.log" 2>&1 || {
  echo "Build failed. See $OUT.build.log"; grep -E "error:" "$OUT.build.log" | sort -u | head -20; exit 1; }

APP_DIR=$(xcodebuild -project Kyjue.xcodeproj -scheme kyjue-Mac -destination 'generic/platform=macOS' -showBuildSettings 2>/dev/null | awk -F' = ' '/ TARGET_BUILD_DIR /{d=$2} /FULL_PRODUCT_NAME /{n=$2} END{print d"/"n}')

mkdir -p "$OUT"
ARCHIVE="$HOME/Documents/kyjue-builds-archive"
# Number new builds after the highest number used in either the builds or the archive folder.
LAST=$(find "$OUT" "$ARCHIVE" -maxdepth 1 -name "build-*" 2>/dev/null | sed -E 's#.*/build-([0-9]+)-.*#\1#' | sort -n | tail -1)
N=$(( 10#${LAST:-0} + 1 ))
DEST="$OUT/build-$(printf %03d "$N")-$(date +%Y%m%d-%H%M)"
mkdir -p "$DEST"
ditto "$APP_DIR" "$DEST/$(basename "$APP_DIR")"
echo "$DEST/$(basename "$APP_DIR")"

# Keep the newest three builds in the archive. Older builds are deleted.
mkdir -p "$ARCHIVE"
for old in "$OUT"/build-*; do
  [ -e "$old" ] && [ "$old" != "$DEST" ] && mv "$old" "$ARCHIVE/"
done
# macOS bash is version 3, so read the list with a loop instead of mapfile.
COUNT=$(ls -d "$ARCHIVE"/build-* 2>/dev/null | wc -l | tr -d ' ')
if [ "$COUNT" -gt 3 ]; then
  ls -d "$ARCHIVE"/build-* | sort -t- -k2 -n | head -n $((COUNT - 3)) | while IFS= read -r stale; do
    rm -rf "$stale"
  done
fi
