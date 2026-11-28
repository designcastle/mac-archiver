# Mac Zip

A fast, native macOS ZIP archiver built with **Swift 6**, **SwiftUI**, and **AppKit** that wraps macOS's built-in compression tools (`/usr/bin/zip`, `/usr/bin/unzip`, `/usr/bin/zipinfo`, and `/usr/bin/bsdtar`) with zero third-party binaries bundled.

![Mac Zip — Create New Archive](docs/screenshots/compress.png)

![Mac Zip — Inspect & Extract](docs/screenshots/extract.png)

## Features

- **Native macOS Engine:** Uses system `/usr/bin/zip`, `/usr/bin/unzip`, `/usr/bin/zipinfo`, and `/usr/bin/bsdtar` directly.
- **AES-256 & ZipCrypto Encryption:** Create and extract strong WinZip **AES-256** archives via `bsdtar` or legacy **ZipCrypto** archives compatible with Finder and Windows Explorer.
- **Optional Keyfile Two-Factor Encryption:** Combine any password with a SHA-256 hashed keyfile (or use a keyfile alone).
- **Safe PTY Password Handling:** Passwords are fed interactively over a controlling pseudo-terminal (`openpty` + `TIOCSCTTY`) with echo disabled—never exposed in CLI arguments or `ps`.
- **Inspect, Search & Test Integrity:** Browse archive contents in a searchable tree, extract all or selected entries, verify integrity checksums without extracting, and optionally wrap multi-item extractions in a Smart Enclosing Folder.
- **Finder Integration:** Supports `.zip` **Open With**, Dock drag-and-drop, **Finder Services**, and **Finder Quick Actions** (`Compress with Mac Zip`, `Compress & Encrypt with Mac Zip`, `Extract Here with Mac Zip`).
- **Live Masked CLI Console:** Toggleable drawer showing the exact native CLI commands and output with passwords masked.

## Requirements

- macOS 15.0 or later
- Xcode / Swift 6.0+ (to build from source)

## Build & Install

```zsh
# Run unit & real-CLI integration tests
swift test

# Build release binary, AppIcon.icns, and ad-hoc signed dist/Mac Zip.app
./scripts/build-app.sh

# Install Finder Quick Actions & register Mac Zip.app (add --copy-to-applications to install to /Applications)
./scripts/install-finder-integration.sh --copy-to-applications
```

## Project Structure

- `Sources/CPTYSpawn/` — Minimal async-signal-safe C helper for PTY spawning and process-group control.
- `Sources/MacZipCore/` — Archive engine, PTY process runner, data models, and Finder Quick Action manager.
- `Sources/MacZipApp/` — Native SwiftUI + AppKit interface, theme, tactile controls, and 3D visual assets.
- `Tests/MacZipCoreTests/` — Round-trip CLI integration tests for compression, AES-256/ZipCrypto/Keyfile encryption, selective extraction, and Finder workflows.
- `scripts/` — Icon generator, `.app` bundle builder, and Finder integration installer.
