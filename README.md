# MacArchiver

A fast, multi-format native macOS archiver built with **Swift 6**, **SwiftUI**, and **AppKit** *(evolved from Mac Zip v1.0)*. Built-in macOS tools (`/usr/bin/bsdtar`, `/usr/bin/zip`, `/usr/bin/unzip`, `/usr/bin/zipinfo`, `/usr/bin/gzip`, `/usr/bin/bzip2`, `/usr/bin/aa`, `/usr/bin/aea`) power the majority of formats natively with zero bundled third-party binaries, while optional CLI tools (`7zz`, `unar`, `rar`) integrate seamlessly with one-click Homebrew installation or manual binary import.

| Dark Mode — Create New Archive | Light Mode — Create New Archive |
| :---: | :---: |
| ![MacArchiver — Create New Archive (Dark)](docs/screenshots/compress.png) | ![MacArchiver — Create New Archive (Light)](docs/screenshots/compress_light.png) |

| Dark Mode — Inspect & Extract | Light Mode — Inspect & Extract |
| :---: | :---: |
| ![MacArchiver — Inspect & Extract (Dark)](docs/screenshots/extract.png) | ![MacArchiver — Inspect & Extract (Light)](docs/screenshots/extract_light.png) |

![MacArchiver — Settings](docs/screenshots/settings.png)

## Download & Install

Download the latest macOS installer (`MacArchiver-1.2-arm64.dmg`) from [**GitHub Releases**](https://github.com/designcastle/mac-archiver/releases/latest):

1. Open `MacArchiver-1.2-arm64.dmg` and drag **MacArchiver** into your **Applications** folder.
2. Launch **MacArchiver** from Applications.
3. *(Optional)* Click **Settings** (`⌘,`) in the top-right toolbar, open the **Finder** tab, and choose **Install / Update Quick Actions** to enable Finder right-click actions (`Compress with MacArchiver`, `Compress & Encrypt with MacArchiver`, `Extract Here with MacArchiver`).

> [!NOTE]
> **macOS Gatekeeper Notice:** This build is ad-hoc signed and is not notarized with an Apple Developer ID certificate. If macOS says *"MacArchiver cannot be opened because Apple cannot check it for malicious software"* (or *"is damaged"* due to the browser quarantine flag):
> - **Option 1 (Terminal):** Run `xattr -cr "/Applications/MacArchiver.app"` once, then open **MacArchiver** normally.
> - **Option 2 (System Settings):** Open **System Settings → Privacy & Security**, scroll to the Security section, and click **Open Anyway**.

## What's New in v1.2

- **Adaptive Light & Dark Modes:** Full **Frosted Silver & Brushed Aluminum** Light Mode alongside **Obsidian Glass & Brushed Aluminum** Dark Mode, with automatic macOS System appearance tracking (`Follow System`).
- **Instant Top-Bar Theme Toggle:** Single-click the Sun/Moon toolbar button to flip Light ↔ Dark immediately, or right-click to pick **Follow System**, **Light Mode**, or **Dark Mode**.
- **Native 3-Tab Settings Window (`⌘,`):** Unified native macOS Settings window with **General** (Appearance, Default Format & Compression Level, Metadata/Symlink & Extraction defaults, auto-reveal in Finder, Reset Defaults), **Formats & Tools**, and **Finder** tabs, persisted across launches.

## What's New in v1.1

- **15 Archive & Stream Formats:** Native support for `ZIP`, `TAR.ZST`, `TAR.GZ`, `TAR.XZ`, `TAR.BZ2`, `TAR`, single-file `GZ` & `BZ2`, Apple Archive (`AAR` / `AEA`), native unencrypted `7Z`, and read-only `ISO` / `CPIO` / `XAR`, plus optional `7zz` (AES-256 `.7z`, hidden filenames, split `.7z`) and `unar` / `rar` (RAR5 & RAR creation).
- **Interactive Format Chooser & Live Hover Guide:** Click the metallic format badge beside `Archive Name` to browse formats by category and hover any entry to see a plain-English summary, **Best for** tag, and **Speed / Compression Ratio / Compatibility** chips.
- **One-Click Optional Tool Setup:** Integrated `ToolRegistry` and **Formats & Tools** panel (`⌘,`) with one-click Homebrew install (`brew install sevenzip`, `brew install unar`, `brew install --cask rar`), copyable commands, download links, and **Locate Binary…** import into `~/Library/Application Support/MacArchiver/bin/`.
- **Two-Factor Encryption & Safe PTY Passwords:** Combine any password with a SHA-256 **Keyfile** (`ZIP`, `7Z`, `AEA`); passwords are fed over a controlling pseudo-terminal (`openpty` + `TIOCSCTTY`) or `0600` wiped ephemeral files and never exposed in process argument lists.

## Supported Formats

| Format | Create | Inspect & Extract | Encryption | Backend |
| :--- | :---: | :---: | :--- | :--- |
| **ZIP** (`.zip`) | Native | Native | AES-256, ZipCrypto, Keyfile | `zip` / `unzip` / `bsdtar` |
| **TAR + Zstd** (`.tar.zst`, `.tzst`) | Native | Native | — | `bsdtar --zstd` |
| **TAR + Gzip** (`.tar.gz`, `.tgz`) | Native | Native | — | `bsdtar` |
| **TAR + XZ** (`.tar.xz`, `.txz`) | Native | Native | — | `bsdtar` |
| **TAR + Bzip2** (`.tar.bz2`, `.tbz2`) & **TAR** | Native | Native | — | `bsdtar` |
| **Gzip / Bzip2** (`.gz`, `.bz2` single-file) | Native | Native | — | `gzip` / `bzip2` |
| **Apple Archive** (`.aar` / `.aea`) | Native | Native | Scrypt + AES-CTR (`.aea`), Keyfile | `aa` / `aea` |
| **7-Zip** (`.7z`) | Native (unenc.) / `7zz` | Native / `7zz` | AES-256 + Header Enc., Keyfile (`7zz`) | `bsdtar` → `7zz` |
| **RAR** (`.rar`) | Optional (`rar`) | Native basic / `unar` | Encrypted RAR5 (`unar` / `unrar`) | `bsdtar` → `unar` / `rar` |
| **ISO / CPIO / XAR** | — | Native | — | `bsdtar` |

## Requirements

- macOS 15.0 or later (Apple Silicon `arm64`)
- Xcode / Swift 6.0+ (if building from source)

## Build & Package from Source

```zsh
# Run unit & real-CLI integration tests
swift test

# Build release MacArchiver.app
./scripts/build-app.sh

# Package compressed dist/MacArchiver-<version>-<arch>.dmg + .sha256 checksum
./scripts/package-dmg.sh

# Install Finder Quick Actions & register MacArchiver.app
./scripts/install-finder-integration.sh --copy-to-applications
```

## Project Structure

- `Sources/CPTYSpawn/` — Minimal async-signal-safe C helper for PTY spawning and process-group control.
- `Sources/MacArchiverCore/` — Format detection, `ToolRegistry`, modular backends (`ZipBackend`, `BsdtarBackend`, `AppleArchiveBackend`, `SevenZipBackend`, `RarBackend`), PTY runner, and Finder Quick Action manager.
- `Sources/MacArchiverApp/` — Native SwiftUI + AppKit interface, adaptive Light & Dark themes, native 3-tab Settings window, hover Format Guide, tool installer UI, and 3D assets.
- `Tests/MacArchiverCoreTests/` — Multi-format real-CLI integration tests, tool registry tests, and Finder workflow tests.
- `scripts/` — Icon generator, `.app` bundle builder, `.dmg` packager, and Finder integration installer.
