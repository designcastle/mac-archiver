import Foundation
import Testing
@testable import MacArchiverCore

@Suite("Multi-Format ArchiveEngine Real CLI Tests")
struct MultiFormatEngineTests {
    private let engine = ArchiveEngine(toolRegistry: ToolRegistry(
        appBinDirectory: URL(fileURLWithPath: "/nonexistent-bin"),
        searchDirectories: [URL(fileURLWithPath: "/usr/bin")]
    ))

    private func withTempDir(_ body: (URL) async throws -> Void) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacArchiverTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try await body(dir)
    }

    private func writeFile(_ url: URL, content: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
    }

    @Test("ZIP AES-256 + Keyfile round-trip and wrong password")
    func zipAES256KeyfileRoundTrip() async throws {
        try await withTempDir { dir in
            let src = dir.appendingPathComponent("Docs/report [final].txt")
            try writeFile(src, content: String(repeating: "ZipAESKeyfile-", count: 40))
            let keyfile = dir.appendingPathComponent("master.key")
            try writeFile(keyfile, content: "random-key-material-xyz")

            let zipURL = dir.appendingPathComponent("bundle.zip")
            try await engine.createArchive(
                inputs: [dir.appendingPathComponent("Docs")],
                options: CompressionOptions(
                    outputURL: zipURL,
                    format: .zip,
                    level: .balanced,
                    encryption: .aes256,
                    password: "VaultPassword123",
                    keyfileURL: keyfile
                )
            )

            let summary = try await engine.inspect(archiveURL: zipURL)
            #expect(summary.format == .zip)
            #expect(summary.encryptionKind == .aes256)
            #expect(summary.fileCount == 1)

            let badOut = dir.appendingPathComponent("bad_out", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: zipURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: badOut, password: "VaultPassword123")
                )
            }

            let okOut = dir.appendingPathComponent("ok_out", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: zipURL,
                summary: summary,
                options: ExtractionOptions(destinationDirectory: okOut, password: "VaultPassword123", keyfileURL: keyfile)
            )
            let extracted = try String(contentsOf: okOut.appendingPathComponent("Docs/report [final].txt"), encoding: .utf8)
            #expect(extracted == String(repeating: "ZipAESKeyfile-", count: 40))
        }
    }

    @Test("Tarball formats: tar, tar.gz, tar.zst, tar.xz, tar.bz2 round-trip + DS_Store exclusion")
    func tarballFormatsRoundTrip() async throws {
        try await withTempDir { dir in
            let bundle = dir.appendingPathComponent("Project", isDirectory: true)
            try writeFile(bundle.appendingPathComponent("hello world.txt"), content: String(repeating: "TarballPayload-", count: 30))
            try writeFile(bundle.appendingPathComponent("nested/data.json"), content: "{\"ok\":true}")
            try writeFile(bundle.appendingPathComponent(".DS_Store"), content: "junk")

            for fmt in [ArchiveFormat.tar, .tarGz, .tarZst, .tarXz, .tarBz2] {
                let outArchive = dir.appendingPathComponent("out.\(fmt.primaryExtension)")
                try await engine.createArchive(
                    inputs: [bundle],
                    options: CompressionOptions(outputURL: outArchive, format: fmt, level: .balanced, excludeMacMetadata: true)
                )

                let summary = try await engine.inspect(archiveURL: outArchive)
                #expect(summary.format == fmt)
                #expect(summary.fileCount == 2)
                #expect(!summary.entries.contains(where: { $0.path.contains(".DS_Store") }))

                let integrity = try await engine.testArchive(archiveURL: outArchive, summary: summary)
                #expect(integrity.passed)

                let extractDir = dir.appendingPathComponent("extract_\(fmt.rawValue)", isDirectory: true)
                _ = try await engine.extractArchive(
                    archiveURL: outArchive,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: extractDir, smartEnclosingFolder: true)
                )
                let content = try String(contentsOf: extractDir.appendingPathComponent("Project/nested/data.json"), encoding: .utf8)
                #expect(content == "{\"ok\":true}")
            }
        }
    }

    @Test("Single-file gzip and bzip2 streams + multi-file rejection")
    func singleFileStreamsRoundTrip() async throws {
        try await withTempDir { dir in
            let fileA = dir.appendingPathComponent("notes.txt")
            let fileB = dir.appendingPathComponent("extra.txt")
            let text = String(repeating: "StreamLine-0123456789\n", count: 50)
            try writeFile(fileA, content: text)
            try writeFile(fileB, content: "extra")

            for fmt in [ArchiveFormat.gzip, .bzip2] {
                // Multi-file rejection
                let badOut = dir.appendingPathComponent("bad.\(fmt.primaryExtension)")
                await #expect(throws: ArchiveError.self) {
                    try await engine.createArchive(
                        inputs: [fileA, fileB],
                        options: CompressionOptions(outputURL: badOut, format: fmt)
                    )
                }

                let streamURL = dir.appendingPathComponent("notes.txt.\(fmt.primaryExtension)")
                try await engine.createArchive(
                    inputs: [fileA],
                    options: CompressionOptions(outputURL: streamURL, format: fmt, level: .best)
                )

                let summary = try await engine.inspect(archiveURL: streamURL)
                #expect(summary.format == fmt)
                #expect(summary.fileCount == 1)

                let integrity = try await engine.testArchive(archiveURL: streamURL, summary: summary)
                #expect(integrity.passed)

                let outDir = dir.appendingPathComponent("out_\(fmt.rawValue)", isDirectory: true)
                let extractedURL = try await engine.extractArchive(
                    archiveURL: streamURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: outDir)
                )
                #expect(try String(contentsOf: extractedURL, encoding: .utf8) == text)
            }
        }
    }

    @Test("Native unencrypted 7z via bsdtar round-trip")
    func native7zRoundTrip() async throws {
        try await withTempDir { dir in
            let src = dir.appendingPathComponent("Assets", isDirectory: true)
            try writeFile(src.appendingPathComponent("readme.md"), content: String(repeating: "# 7z Native\n", count: 25))

            let archive7z = dir.appendingPathComponent("assets.7z")
            try await engine.createArchive(
                inputs: [src],
                options: CompressionOptions(outputURL: archive7z, format: .sevenZip, level: .balanced)
            )

            let summary = try await engine.inspect(archiveURL: archive7z)
            #expect(summary.format == .sevenZip)
            #expect(summary.fileCount == 1)

            let extractDir = dir.appendingPathComponent("out7z", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: archive7z,
                summary: summary,
                options: ExtractionOptions(destinationDirectory: extractDir)
            )
            let decoded = try String(contentsOf: extractDir.appendingPathComponent("Assets/readme.md"), encoding: .utf8)
            #expect(decoded == String(repeating: "# 7z Native\n", count: 25))
        }
    }

    @Test("Apple Archive (.aar) and Apple Encrypted Archive (.aea) round-trip + wrong password")
    func appleArchiveAndEncryptedRoundTrip() async throws {
        try await withTempDir { dir in
            let folder = dir.appendingPathComponent("AppleDocs", isDirectory: true)
            try writeFile(folder.appendingPathComponent("manifest.json"), content: "{\"apple\":true}")
            try writeFile(folder.appendingPathComponent("sub/notes.txt"), content: String(repeating: "AppleArchiveContent-", count: 20))

            // 1. Unencrypted .aar
            let aarURL = dir.appendingPathComponent("docs.aar")
            try await engine.createArchive(
                inputs: [folder],
                options: CompressionOptions(outputURL: aarURL, format: .appleArchive, level: .balanced)
            )
            let aarSummary = try await engine.inspect(archiveURL: aarURL)
            #expect(aarSummary.format == .appleArchive)
            #expect(aarSummary.fileCount == 2)

            let aarOut = dir.appendingPathComponent("out_aar", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: aarURL,
                summary: aarSummary,
                options: ExtractionOptions(destinationDirectory: aarOut)
            )
            #expect(try String(contentsOf: aarOut.appendingPathComponent("AppleDocs/manifest.json"), encoding: .utf8) == "{\"apple\":true}")

            // 2. Encrypted .aea (aea requires >=20 chars or keyfile)
            let aeaURL = dir.appendingPathComponent("docs.aea")
            let aeaPassword = "AppleSecret#2026Longer!"
            try await engine.createArchive(
                inputs: [folder],
                options: CompressionOptions(
                    outputURL: aeaURL,
                    format: .appleEncryptedArchive,
                    level: .balanced,
                    encryption: .aes256,
                    password: aeaPassword
                )
            )

            // Inspect without password detects header encryption
            let lockedSummary = try await engine.inspect(archiveURL: aeaURL)
            #expect(lockedSummary.format == .appleEncryptedArchive)
            #expect(lockedSummary.isHeaderEncrypted)
            #expect(lockedSummary.encryptionKind == .appleScrypt)

            // Wrong password fails
            let badOut = dir.appendingPathComponent("out_aea_bad", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: aeaURL,
                    summary: lockedSummary,
                    options: ExtractionOptions(destinationDirectory: badOut, password: "WrongPasswordThatIsLongEnough!")
                )
            }

            // Inspect with password reveals entries
            let unlockedSummary = try await engine.inspect(archiveURL: aeaURL, password: aeaPassword)
            #expect(!unlockedSummary.isHeaderEncrypted)
            #expect(unlockedSummary.fileCount == 2)

            // Integrity check & extract with right password
            let testRes = try await engine.testArchive(archiveURL: aeaURL, summary: unlockedSummary, password: aeaPassword)
            #expect(testRes.passed)

            let okOut = dir.appendingPathComponent("out_aea_ok", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: aeaURL,
                summary: unlockedSummary,
                options: ExtractionOptions(destinationDirectory: okOut, password: aeaPassword)
            )
            let notes = try String(contentsOf: okOut.appendingPathComponent("AppleDocs/sub/notes.txt"), encoding: .utf8)
            #expect(notes == String(repeating: "AppleArchiveContent-", count: 20))
        }
    }
}
