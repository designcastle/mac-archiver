#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_BUNDLE="$ROOT_DIR/dist/MacArchiver.app"

if [[ ! -d "$APP_BUNDLE" ]]; then
    "$SCRIPT_DIR/build-app.sh"
fi

TARGET_BUNDLE="$APP_BUNDLE"
if [[ "${1:-}" == "--copy-to-applications" ]]; then
    echo "==> Copying MacArchiver.app to /Applications..."
    rm -rf "/Applications/MacArchiver.app"
    cp -R "$APP_BUNDLE" "/Applications/MacArchiver.app"
    TARGET_BUNDLE="/Applications/MacArchiver.app"
fi

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
    echo "==> Registering $TARGET_BUNDLE with LaunchServices..."
    "$LSREGISTER" -f "$TARGET_BUNDLE"
fi

echo "==> Installing Finder Quick Actions to ~/Library/Services..."
"$TARGET_BUNDLE/Contents/MacOS/MacArchiver" --install-quick-actions

for wf in \
    "$HOME/Library/Services/Compress with MacArchiver.workflow" \
    "$HOME/Library/Services/Compress & Encrypt with MacArchiver.workflow" \
    "$HOME/Library/Services/Extract Here with MacArchiver.workflow"; do
    plutil -lint "$wf/Contents/Info.plist"
    plutil -lint "$wf/Contents/document.wflow"
done

if [[ -x "/System/Library/CoreServices/pbs" ]]; then
    /System/Library/CoreServices/pbs -update || true
fi

echo "==> Finder integration installed and verified!"
