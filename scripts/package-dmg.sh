#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

"$SCRIPT_DIR/build-app.sh"

APP_BUNDLE="$ROOT_DIR/dist/Mac Zip.app"
INFO_PLIST="$APP_BUNDLE/Contents/Info.plist"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$INFO_PLIST")"
ARCH="$(/usr/bin/lipo -archs "$APP_BUNDLE/Contents/MacOS/MacZip" | tr ' ' '-')"

DMG_NAME="Mac-Zip-${VERSION}-${ARCH}.dmg"
DMG_PATH="$ROOT_DIR/dist/$DMG_NAME"
SHA_PATH="${DMG_PATH}.sha256"

STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/maczip-dmg-XXXXXX")"
MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/maczip-mount-XXXXXX")"

cleanup() {
    if mount | grep -q "$MOUNT_DIR"; then
        hdiutil detach "$MOUNT_DIR" -quiet || hdiutil detach "$MOUNT_DIR" -force -quiet || true
    fi
    rm -rf "$STAGE_DIR" "$MOUNT_DIR"
}
trap cleanup EXIT

echo "==> Staging DMG contents..."
ditto "$APP_BUNDLE" "$STAGE_DIR/Mac Zip.app"
ln -s /Applications "$STAGE_DIR/Applications"

rm -f "$DMG_PATH" "$SHA_PATH"

echo "==> Creating compressed DMG ($DMG_NAME)..."
hdiutil create \
    -volname "Mac Zip ${VERSION}" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    -imagekey zlib-level=9 \
    "$DMG_PATH"

echo "==> Verifying DMG integrity..."
hdiutil verify "$DMG_PATH"

echo "==> Verifying signed app bundle inside mounted DMG..."
hdiutil attach "$DMG_PATH" -mountpoint "$MOUNT_DIR" -nobrowse -readonly -quiet
codesign --verify --deep --strict "$MOUNT_DIR/Mac Zip.app"
hdiutil detach "$MOUNT_DIR" -quiet

echo "==> Generating SHA-256 checksum..."
(cd "$ROOT_DIR/dist" && shasum -a 256 "$DMG_NAME" > "${DMG_NAME}.sha256")
cat "$SHA_PATH"

echo "==> Release package ready: $DMG_PATH"
