#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building MacArchiver (Release)..."
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/MacArchiver"

if [[ ! -x "$BIN_PATH" ]]; then
    echo "Error: Built binary not found at $BIN_PATH" >&2
    exit 1
fi

APP_BUNDLE="$ROOT_DIR/dist/MacArchiver.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/MacArchiver"
chmod +x "$MACOS_DIR/MacArchiver"

ASSETS_SRC="$ROOT_DIR/Sources/MacArchiverApp/Resources/Assets"
if [[ -d "$ASSETS_SRC" ]]; then
    echo "==> Copying 3D UI assets..."
    mkdir -p "$RESOURCES_DIR/Assets"
    cp "$ASSETS_SRC"/*.png "$RESOURCES_DIR/Assets/"
fi

if [[ -d "$BIN_DIR/MacArchiver_MacArchiverApp.bundle" ]]; then
    cp -R "$BIN_DIR/MacArchiver_MacArchiverApp.bundle" "$RESOURCES_DIR/"
fi

echo "==> Generating AppIcon.icns..."
swift "$SCRIPT_DIR/generate-icon.swift" "$RESOURCES_DIR/AppIcon.icns" "$ASSETS_SRC/app_icon_source.png"

echo "==> Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleDisplayName</key>
	<string>MacArchiver</string>
	<key>CFBundleExecutable</key>
	<string>MacArchiver</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIdentifier</key>
	<string>com.macarchiver.app</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>MacArchiver</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.1</string>
	<key>CFBundleVersion</key>
	<string>2</string>
	<key>LSApplicationCategoryType</key>
	<string>public.app-category.utilities</string>
	<key>LSMinimumSystemVersion</key>
	<string>15.0</string>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>CFBundleDocumentTypes</key>
	<array>
		<dict>
			<key>CFBundleTypeName</key>
			<string>Archive</string>
			<key>CFBundleTypeRole</key>
			<string>Editor</string>
			<key>LSHandlerRank</key>
			<string>Alternate</string>
			<key>LSItemContentTypes</key>
			<array>
				<string>public.zip-archive</string>
				<string>com.pkware.zip-archive</string>
				<string>org.gnu.gnu-zip-archive</string>
				<string>org.gnu.gnu-zip-tar-archive</string>
				<string>public.tar-archive</string>
				<string>org.tukaani.xz-archive</string>
				<string>org.bzip.bzip2-archive</string>
				<string>org.7-zip.7-zip-archive</string>
				<string>com.rarlab.rar-archive</string>
				<string>public.archive</string>
			</array>
			<key>CFBundleTypeExtensions</key>
			<array>
				<string>zip</string>
				<string>tar</string>
				<string>tgz</string>
				<string>gz</string>
				<string>bz2</string>
				<string>tbz2</string>
				<string>xz</string>
				<string>txz</string>
				<string>zst</string>
				<string>tzst</string>
				<string>7z</string>
				<string>rar</string>
				<string>aar</string>
				<string>aea</string>
				<string>iso</string>
				<string>cpio</string>
				<string>xar</string>
			</array>
		</dict>
	</array>
	<key>CFBundleURLTypes</key>
	<array>
		<dict>
			<key>CFBundleURLName</key>
			<string>com.macarchiver.app.url</string>
			<key>CFBundleURLSchemes</key>
			<array>
				<string>macarchiver</string>
			</array>
		</dict>
	</array>
	<key>NSServices</key>
	<array>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>Compress with MacArchiver</string>
			</dict>
			<key>NSMessage</key>
			<string>compressFiles</string>
			<key>NSPortName</key>
			<string>MacArchiver</string>
			<key>NSSendFileTypes</key>
			<array>
				<string>public.item</string>
			</array>
		</dict>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>Compress &amp; Encrypt with MacArchiver</string>
			</dict>
			<key>NSMessage</key>
			<string>compressAndEncryptFiles</string>
			<key>NSPortName</key>
			<string>MacArchiver</string>
			<key>NSSendFileTypes</key>
			<array>
				<string>public.item</string>
			</array>
		</dict>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>Extract with MacArchiver</string>
			</dict>
			<key>NSMessage</key>
			<string>extractArchive</string>
			<key>NSPortName</key>
			<string>MacArchiver</string>
			<key>NSSendFileTypes</key>
			<array>
				<string>public.archive</string>
				<string>public.zip-archive</string>
			</array>
		</dict>
		<dict>
			<key>NSMenuItem</key>
			<dict>
				<key>default</key>
				<string>Extract Here with MacArchiver</string>
			</dict>
			<key>NSMessage</key>
			<string>extractHere</string>
			<key>NSPortName</key>
			<string>MacArchiver</string>
			<key>NSSendFileTypes</key>
			<array>
				<string>public.archive</string>
				<string>public.zip-archive</string>
			</array>
		</dict>
	</array>
</dict>
</plist>
PLIST

plutil -lint "$CONTENTS_DIR/Info.plist"

echo "==> Ad-hoc code signing bundle..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
if [[ -x "$LSREGISTER" ]]; then
    echo "==> Registering with LaunchServices..."
    "$LSREGISTER" -f "$APP_BUNDLE" || true
fi

if [[ -x "/System/Library/CoreServices/pbs" ]]; then
    /System/Library/CoreServices/pbs -update || true
fi

echo "==> Built successfully: $APP_BUNDLE"
