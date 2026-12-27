#!/bin/bash
# Puts a freshly built app in a folder and opens it. The copy that is already there stays in place
# until the new one is complete, and comes back if swapping them fails.
#
#   scripts/install.sh build/Tomo.app /Applications
set -euo pipefail

APP=$1
FOLDER=$2
NAME=$(basename "$APP" .app)
TARGET="$FOLDER/$NAME.app"

# In the same folder, so on the same disk: the swap is then two renames, which need no free space.
STAGE=$(mktemp -d "$FOLDER/.$NAME-install.XXXXXX")
NEW="$STAGE/new.app"
OLD="$STAGE/old.app"

# Runs however this script ends.
finish() {
  if [ -e "$OLD" ] && [ ! -e "$TARGET" ] && ! mv "$OLD" "$TARGET"; then
    echo "Could not put the old $NAME back. It is safe in $OLD" >&2
    return
  fi
  rm -rf "$STAGE"
}
trap finish EXIT

cp -R "$APP" "$NEW"
codesign --verify --strict "$NEW"

if [ -e "$TARGET" ]; then
  mv "$TARGET" "$OLD"
fi
mv "$NEW" "$TARGET"

# Opening it while the old one is still quitting would only bring the old one forward.
pkill -x "$NAME" 2>/dev/null || true
tries=50
while pgrep -x "$NAME" > /dev/null; do
  tries=$((tries - 1))
  if [ "$tries" = 0 ]; then
    echo "$TARGET is updated, but the old $NAME is still running. Quit it, then open $NAME." >&2
    exit 1
  fi
  sleep 0.1
done
open "$TARGET"
