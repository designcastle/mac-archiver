import Foundation
import Testing
@testable import MacArchiverCore

@Suite("ArchiveFormat & ToolRegistry Tests")
struct ArchiveFormatAndToolTests {
    @Test("Compound extension detection and magic-byte fallback")
    func formatDetection() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("MacArchiverFmtTest-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tar.zst")) == .tarZst)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tzst")) == .tarZst)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tar.gz")) == .tarGz)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tgz")) == .tarGz)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tar.xz")) == .tarXz)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/bundle.tar.bz2")) == .tarBz2)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/notes.gz")) == .gzip)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/archive.aea")) == .appleEncryptedArchive)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/archive.aar")) == .appleArchive)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/archive.7z")) == .sevenZip)
        #expect(ArchiveFormat.detect(url: URL(fileURLWithPath: "/tmp/archive.rar")) == .rar)

        // Magic-byte fallback on extensionless files
        let magicZip = dir.appendingPathComponent("mystery1")
        try Data([0x50, 0x4B, 0x03, 0x04, 0x00, 0x00]).write(to: magicZip)
        #expect(ArchiveFormat.detect(url: magicZip) == .zip)

        let magic7z = dir.appendingPathComponent("mystery2")
        try Data([0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C, 0x00]).write(to: magic7z)
        #expect(ArchiveFormat.detect(url: magic7z) == .sevenZip)

        let magicRar = dir.appendingPathComponent("mystery3")
        try Data([0x52, 0x61, 0x72, 0x21, 0x1A, 0x07, 0x01]).write(to: magicRar)
        #expect(ArchiveFormat.detect(url: magicRar) == .rar)

        let magicAEA = dir.appendingPathComponent("mystery4")
        try Data([0x41, 0x45, 0x41, 0x31, 0x00, 0x00]).write(to: magicAEA)
        #expect(ArchiveFormat.detect(url: magicAEA) == .appleEncryptedArchive)
    }

    @Test("Extension replacement strips compound extensions cleanly")
    func extensionReplacement() {
        #expect(ArchiveFormat.replacingExtension(of: "Release.tar.gz", with: .sevenZip) == "Release.7z")
        #expect(ArchiveFormat.replacingExtension(of: "Release.tar.zst", with: .zip) == "Release.zip")
        #expect(ArchiveFormat.replacingExtension(of: "MyApp-v2.0", with: .tarXz) == "MyApp-v2.0.tar.xz")
        #expect(ArchiveFormat.replacingExtension(of: "notes.txt.gz", with: .bzip2) == "notes.txt.bz2")
    }

    @Test("ToolRegistry isolated binary import and missingTool error")
    func toolRegistryImportAndMissingTool() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("MacArchiverTools-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        let binDir = tempRoot.appendingPathComponent("bin", isDirectory: true)
        let registry = ToolRegistry(appBinDirectory: binDir, searchDirectories: [binDir])

        // Empty registry reports missing tools
        let emptySnap = registry.snapshot()
        #expect(!emptySnap.isInstalled(.sevenZip))
        #expect(!emptySnap.isInstalled(.unar))
        #expect(!emptySnap.isInstalled(.rar))

        // Attempting encrypted .7z without 7zz throws missingTool(.sevenZip)
        let sample = tempRoot.appendingPathComponent("sample.txt")
        try Data("hello".utf8).write(to: sample)
        let engine = ArchiveEngine(toolRegistry: registry)
        let out7z = tempRoot.appendingPathComponent("enc.7z")

        await #expect(throws: ArchiveError.self) {
            try await engine.createArchive(
                inputs: [sample],
                options: CompressionOptions(outputURL: out7z, format: .sevenZip, encryption: .aes256, password: "secret")
            )
        }

        // Import a mock executable binary for 7zz and verify snapshot detects it
        let fakeBin = tempRoot.appendingPathComponent("7zz")
        try Data("#!/bin/sh\necho '7-Zip 24.08'\n".utf8).write(to: fakeBin)
        let importedURL = try registry.importBinary(from: fakeBin, for: .sevenZip)
        #expect(fm.isExecutableFile(atPath: importedURL.path))

        let populatedSnap = registry.snapshot()
        #expect(populatedSnap.isInstalled(.sevenZip))
        #expect(populatedSnap.status(for: .sevenZip).installSource == "App Local")
    }
}
