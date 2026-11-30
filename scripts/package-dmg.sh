#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

"$SCRIPT_DIR/build-app.sh"

APP_BUNDLE="$ROOT_DIR/dist/MacArchiver.app"
INFO_PLIST="$APP_BUNDLE/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"
ARCH="$(/usr/bin/lipo -archs "$APP_BUNDLE/Contents/MacOS/MacArchiver" | tr ' ' '-')"

DMG_NAME="MacArchiver-${VERSION}-${ARCH}.dmg"
DMG_PATH="$ROOT_DIR/dist/$DMG_NAME"
SHA_PATH="${DMG_PATH}.sha256"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/macarchiver-dmg-XXXXXX")"
MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/macarchiver-mount-XXXXXX")"

cleanup() {
    if mount | grep -q "$MOUNT_DIR"; then
        hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet || true
    fi
    rm -rf "$STAGE_DIR" "$MOUNT_DIR"
}
trap cleanup EXIT

ditto "$APP_BUNDLE" "$STAGE_DIR/MacArchiver.app"
ln -s /Applications "$STAGE_DIR/Applications"

rm -f "$DMG_PATH" "$SHA_PATH"

hdiutil create \
    -volname "MacArchiver ${VERSION}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

hdiutil verify "$DMG_PATH"
hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT_DIR" -nobrowse -readonly -quiet
codesign --verify --deep --strict "$MOUNT_DIR/MacArchiver.app"
hdiutil detach "$MOUNT_DIR" -quiet

(cd "$ROOT_DIR/dist" && shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256")
cat "$SHA_PATH"
echo "==> Release DMG ready: $DMG_PATH"
