#!/bin/bash
# Builds Tomo.app into ./build. Needs a Mac with Xcode or the Command Line Tools.
#
#   ./build.sh               build for this Mac
#   ./build.sh --universal   build for Apple silicon and Intel (what a release uses)
#   ./build.sh --install     build, copy to /Applications, and open it
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Tomo"
APP="build/$APP_NAME.app"
UNIVERSAL=0
INSTALL=0
for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --install) INSTALL=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [ "$UNIVERSAL" = 1 ]; then
  # Newer Swift tools put both builds at the same path, so copy each one out before the next.
  HALVES="build/halves"
  rm -rf "$HALVES"
  mkdir -p "$HALVES"
  for arch in arm64 x86_64; do
    swift build -c release --arch "$arch"
    cp "$(swift build -c release --arch "$arch" --show-bin-path)/$APP_NAME" "$HALVES/$arch"
  done
  lipo -create -output "$APP/Contents/MacOS/$APP_NAME" "$HALVES/arm64" "$HALVES/x86_64"
  rm -rf "$HALVES"
else
  swift build -c release
  cp "$(swift build -c release --show-bin-path)/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"

# Tomo draws its own icon, so the build asks the fresh binary for it.
ICONSET="build/AppIcon.iconset"
rm -rf "$ICONSET"
if "$APP/Contents/MacOS/$APP_NAME" --render-icon "$ICONSET" \
  && iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"; then
  rm -rf "$ICONSET"
else
  echo "warning: could not make the app icon, carrying on without it" >&2
fi

# Signed "ad hoc": enough for macOS to run it on the Mac that receives it, with no Apple account.
codesign --force --sign - "$APP"
echo "Built $APP"

if [ "$INSTALL" = 1 ]; then
  bash scripts/install.sh "$APP" /Applications
  echo "Installed in /Applications and opened."
fi
