import AppKit
import Foundation
import MacArchiverCore
import SwiftUI

@MainActor
enum ScreenshotRenderer {
    static func renderAll(to outputDir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: outputDir, withIntermediateDirectories: true)

        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)

        let state = AppState.shared
        let previousMode = state.appearanceMode
        defer {
            state.appearanceMode = previousMode
            state.applyAppearance()
        }

        state.appearanceMode = .dark
        configureCompressState(state)
        try renderWindow(
            state: state,
            appearance: .darkAqua,
            outputURL: outputDir.appendingPathComponent("compress.png")
        )

        configureExtractState(state)
        try renderWindow(
            state: state,
            appearance: .darkAqua,
            outputURL: outputDir.appendingPathComponent("extract.png")
        )

        state.appearanceMode = .light
        configureCompressState(state)
        try renderWindow(
            state: state,
            appearance: .aqua,
            outputURL: outputDir.appendingPathComponent("compress_light.png")
        )

        configureExtractState(state)
        try renderWindow(
            state: state,
            appearance: .aqua,
            outputURL: outputDir.appendingPathComponent("extract_light.png")
        )

        state.appearanceMode = .system
        state.settingsTab = .general
        try renderSettingsWindow(
            state: state,
            appearance: .aqua,
            outputURL: outputDir.appendingPathComponent("settings.png")
        )
    }

    private static func configureCompressState(_ state: AppState) {
        state.mode = .compress
        state.selectedFormat = .tarZst
        state.clearStagedItems()
        state.archiveName = "Release-Bundle.tar.zst"
        state.hasCustomArchiveName = true
        state.destinationDirectory = URL(fileURLWithPath: "/Users/mac/Desktop")
        state.hasCustomDestination = true
        state.compressionLevel = .balanced
        state.encryptionEnabled = false
        state.excludeMacMetadata = true
        state.preserveSymlinks = true
        state.splitEnabled = false
        state.showConsole = false
        state.banner = nil
    }

    private static func configureExtractState(_ state: AppState) {
        let now = Date()
        let entries: [ArchiveEntry] = [
            ArchiveEntry(path: "Icons/", isDirectory: true, uncompressedSize: 0, compressedSize: 0, compressionMethod: "stor", modifiedDate: now, permissions: "drwxr-xr-x", isEncrypted: false, encryptionKind: .none),
            ArchiveEntry(path: "Icons/AppIcon.icns", isDirectory: false, uncompressedSize: 1_840_000, compressedSize: 1_120_000, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "Icons/hero_compress.png", isDirectory: false, uncompressedSize: 694_000, compressedSize: 610_000, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "Mockups/", isDirectory: true, uncompressedSize: 0, compressedSize: 0, compressionMethod: "stor", modifiedDate: now, permissions: "drwxr-xr-x", isEncrypted: false, encryptionKind: .none),
            ArchiveEntry(path: "Mockups/MacArchiver.fig", isDirectory: false, uncompressedSize: 14_200_000, compressedSize: 8_450_000, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "Docs/", isDirectory: true, uncompressedSize: 0, compressedSize: 0, compressionMethod: "stor", modifiedDate: now, permissions: "drwxr-xr-x", isEncrypted: false, encryptionKind: .none),
            ArchiveEntry(path: "Docs/ReleaseNotes.pdf", isDirectory: false, uncompressedSize: 2_450_000, compressedSize: 1_680_000, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "README.md", isDirectory: false, uncompressedSize: 8_420, compressedSize: 3_110, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "LICENSE.txt", isDirectory: false, uncompressedSize: 1_090, compressedSize: 620, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip),
            ArchiveEntry(path: "manifest.json", isDirectory: false, uncompressedSize: 4_850, compressedSize: 1_420, compressionMethod: "lzma2", modifiedDate: now, permissions: "-rw-r--r--", isEncrypted: true, encryptionKind: .aes256SevenZip)
        ]

        let archiveURL = URL(fileURLWithPath: "/Users/mac/Downloads/Design-Assets-v2.7z")
        state.mode = .extract
        state.extractMissingTool = nil
        state.archiveURL = archiveURL
        state.archiveSummary = ArchiveSummary(
            archiveURL: archiveURL,
            format: .sevenZip,
            archiveFileSize: 11_865_170,
            entries: entries
        )
        state.selectedEntryIDs = ["README.md"]
        state.searchQuery = ""
        state.extractDestination = URL(fileURLWithPath: "/Users/mac/Downloads")
        state.smartEnclosingFolder = true
        state.overwritePolicy = .skip
        state.showConsole = false
        state.banner = nil
    }

    private static func renderWindow(
        state: AppState,
        appearance: NSAppearance.Name,
        outputURL: URL
    ) throws {
        try captureView(
            ScreenshotWindowFrame(width: 1040, height: 685)
                .environment(state),
            canvasWidth: 1040 + 48,
            canvasHeight: 685 + 48,
            appearance: appearance,
            outputURL: outputURL
        )
    }

    private static func renderSettingsWindow(
        state: AppState,
        appearance: NSAppearance.Name,
        outputURL: URL
    ) throws {
        let colorScheme: ColorScheme = appearance == .darkAqua ? .dark : .light
        try captureView(
            SettingsScreenshotFrame(width: 620, height: 635)
                .environment(state)
                .preferredColorScheme(colorScheme),
            canvasWidth: 620 + 48,
            canvasHeight: 635 + 48,
            appearance: appearance,
            outputURL: outputURL
        )
    }

    private static func captureView<Content: View>(
        _ content: Content,
        canvasWidth: CGFloat,
        canvasHeight: CGFloat,
        appearance: NSAppearance.Name,
        outputURL: URL
    ) throws {
        let pad: CGFloat = 24
        let nsAppearance = NSAppearance(named: appearance)
        NSApplication.shared.appearance = nsAppearance

        let framedView = content
            .padding(pad)
            .frame(width: canvasWidth, height: canvasHeight)
            .background(Color.clear)

        let hostingView = NSHostingView(rootView: framedView)
        hostingView.frame = NSRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
        hostingView.wantsLayer = true
        hostingView.appearance = nsAppearance

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.appearance = nsAppearance
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = hostingView

        window.layoutIfNeeded()
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        hostingView.layoutSubtreeIfNeeded()

        let scale = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(canvasWidth) * scale,
            pixelsHigh: Int(canvasHeight) * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            throw ArchiveError.processFailed(exitCode: 1, message: "Failed to allocate screenshot bitmap.")
        }
        rep.size = NSSize(width: canvasWidth, height: canvasHeight)

        hostingView.cacheDisplay(in: hostingView.bounds, to: rep)
        guard let pngData = rep.representation(using: .png, properties: [:]) else {
            throw ArchiveError.processFailed(exitCode: 1, message: "Failed to encode PNG screenshot.")
        }
        try pngData.write(to: outputURL)
    }
}

private struct ScreenshotWindowFrame: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            MainWindowView()
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(MacArchiverTheme.borderStrong, lineWidth: 1)
                )

            HStack(spacing: 8) {
                Circle().fill(Color(red: 1.0, green: 0.373, blue: 0.337)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 1.0, green: 0.741, blue: 0.180)).frame(width: 12, height: 12)
                Circle().fill(Color(red: 0.153, green: 0.788, blue: 0.247)).frame(width: 12, height: 12)
            }
            .padding(.leading, 20)
            .padding(.top, 26)
        }
        .shadow(color: .black.opacity(0.55), radius: 18, y: 8)
    }
}

private struct SettingsScreenshotFrame: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                MacArchiverTheme.chromeGradient

                HStack(spacing: 8) {
                    Circle().fill(Color(red: 1.0, green: 0.373, blue: 0.337)).frame(width: 12, height: 12)
                    Circle().fill(Color(red: 1.0, green: 0.741, blue: 0.180)).frame(width: 12, height: 12)
                    Circle().fill(Color(red: 0.153, green: 0.788, blue: 0.247)).frame(width: 12, height: 12)
                    Spacer()
                }
                .padding(.leading, 16)

                Text("MacArchiver Settings")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
            }
            .frame(height: 38)

            EtchedDivider(.horizontal)

            SettingsAndToolsView()
                .frame(width: width, height: height - 40)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(MacArchiverTheme.borderStrong, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
    }
}
