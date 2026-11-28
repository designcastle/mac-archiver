import Foundation
import Testing
@testable import MacZipCore

@Suite("ArchiveEngine Real CLI Tests")
struct ArchiveEngineTests {
    private let engine = ArchiveEngine()

    private func withTempDir(_ body: (URL) async throws -> Void) async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacZipTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try await body(dir)
    }

    private func writeFile(_ url: URL, content: String) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(content.utf8).write(to: url)
    }

    @Test("Unencrypted round-trip with spaces and nested folders")
    func unencryptedRoundTrip() async throws {
        try await withTempDir { dir in
            let srcDir = dir.appendingPathComponent("My Folder", isDirectory: true)
            try writeFile(srcDir.appendingPathComponent("hello world.txt"), content: "Hello native zip!")
            try writeFile(srcDir.appendingPathComponent("nested/deep file.md"), content: "# Title\nContent")

            let zipURL = dir.appendingPathComponent("archive.zip")
            let created = try await engine.createArchive(
                inputs: [srcDir],
                options: CompressionOptions(outputURL: zipURL, level: .balanced, encryption: .none)
            )
            #expect(FileManager.default.fileExists(atPath: created.path))

            let summary = try await engine.inspect(archiveURL: created)
            #expect(summary.encryptionKind == .none)
            #expect(summary.fileCount == 2)
            #expect(summary.entries.contains(where: { $0.path.hasSuffix("hello world.txt") }))
            #expect(summary.entries.contains(where: { $0.path.hasSuffix("nested/deep file.md") }))

            let testResult = try await engine.testArchive(archiveURL: created, summary: summary)
            #expect(testResult.passed)

            let outDir = dir.appendingPathComponent("extracted", isDirectory: true)
            let revealURL = try await engine.extractArchive(
                archiveURL: created,
                summary: summary,
                options: ExtractionOptions(destinationDirectory: outDir, smartEnclosingFolder: true)
            )

            #expect(revealURL.lastPathComponent == "My Folder")
            let extractedText = try String(contentsOf: outDir.appendingPathComponent("My Folder/hello world.txt"), encoding: .utf8)
            #expect(extractedText == "Hello native zip!")
        }
    }

    @Test("ZipCrypto round-trip, wrong password, and integrity check")
    func zipCryptoRoundTripAndWrongPassword() async throws {
        try await withTempDir { dir in
            let fileURL = dir.appendingPathComponent("secret note.txt")
            try writeFile(fileURL, content: String(repeating: "LegacyZipCryptoData-", count: 20))

            let zipURL = dir.appendingPathComponent("legacy.zip")
            try await engine.createArchive(
                inputs: [fileURL],
                options: CompressionOptions(
                    outputURL: zipURL,
                    level: .best,
                    encryption: .zipCrypto,
                    password: "Correct#Password1"
                )
            )

            let summary = try await engine.inspect(archiveURL: zipURL)
            #expect(summary.encryptionKind == .zipCrypto)
            #expect(summary.fileCount == 1)

            // Wrong password on testArchive
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.testArchive(archiveURL: zipURL, summary: summary, password: "WrongPassword")
            }

            // Wrong password on extractArchive
            let badOut = dir.appendingPathComponent("bad_out", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: zipURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: badOut, password: "WrongPassword")
                )
            }

            // Correct password passes integrity and extracts
            let okTest = try await engine.testArchive(archiveURL: zipURL, summary: summary, password: "Correct#Password1")
            #expect(okTest.passed)

            let okOut = dir.appendingPathComponent("ok_out", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: zipURL,
                summary: summary,
                options: ExtractionOptions(destinationDirectory: okOut, password: "Correct#Password1")
            )
            let extracted = try String(contentsOf: okOut.appendingPathComponent("secret note.txt"), encoding: .utf8)
            #expect(extracted == String(repeating: "LegacyZipCryptoData-", count: 20))
        }
    }

    @Test("AES-256 round-trip, wrong password, and integrity check")
    func aes256RoundTripAndWrongPassword() async throws {
        try await withTempDir { dir in
            let fileA = dir.appendingPathComponent("alpha.txt")
            let fileB = dir.appendingPathComponent("sub dir/beta [1].txt")
            try writeFile(fileA, content: String(repeating: "AES256-Payload-", count: 50))
            try writeFile(fileB, content: "Nested AES content")

            let zipURL = dir.appendingPathComponent("secure-aes.zip")
            try await engine.createArchive(
                inputs: [fileA, dir.appendingPathComponent("sub dir")],
                options: CompressionOptions(
                    outputURL: zipURL,
                    level: .balanced,
                    encryption: .aes256,
                    password: "Strong$AESPassword99"
                )
            )

            let summary = try await engine.inspect(archiveURL: zipURL)
            #expect(summary.encryptionKind == .aes256)
            #expect(summary.fileCount == 2)

            // Wrong password on testArchive
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.testArchive(archiveURL: zipURL, summary: summary, password: "Nope")
            }

            // Wrong password on extractArchive
            let badOut = dir.appendingPathComponent("bad_out", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: zipURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: badOut, password: "Nope")
                )
            }

            // Correct password passes test & extracts
            let okTest = try await engine.testArchive(archiveURL: zipURL, summary: summary, password: "Strong$AESPassword99")
            #expect(okTest.passed)

            let okOut = dir.appendingPathComponent("ok_out", isDirectory: true)
            let revealURL = try await engine.extractArchive(
                archiveURL: zipURL,
                summary: summary,
                options: ExtractionOptions(
                    destinationDirectory: okOut,
                    smartEnclosingFolder: true,
                    password: "Strong$AESPassword99"
                )
            )

            // 2 top-level items -> smart enclosing folder named "secure-aes"
            #expect(revealURL.lastPathComponent == "secure-aes")
            let aText = try String(contentsOf: revealURL.appendingPathComponent("alpha.txt"), encoding: .utf8)
            let bText = try String(contentsOf: revealURL.appendingPathComponent("sub dir/beta [1].txt"), encoding: .utf8)
            #expect(aText == String(repeating: "AES256-Payload-", count: 50))
            #expect(bText == "Nested AES content")
        }
    }

    @Test("Exclude .DS_Store and __MACOSX metadata in both zip and AES-256")
    func excludeMacMetadata() async throws {
        try await withTempDir { dir in
            let folder = dir.appendingPathComponent("Bundle", isDirectory: true)
            try writeFile(folder.appendingPathComponent("keep.txt"), content: "keep")
            try writeFile(folder.appendingPathComponent(".DS_Store"), content: "junk")
            try writeFile(folder.appendingPathComponent("._keep.txt"), content: "resource fork")
            try writeFile(folder.appendingPathComponent("__MACOSX/meta"), content: "meta")

            let stdZip = dir.appendingPathComponent("std.zip")
            try await engine.createArchive(
                inputs: [folder],
                options: CompressionOptions(outputURL: stdZip, encryption: .none, excludeMacMetadata: true)
            )
            let stdSummary = try await engine.inspect(archiveURL: stdZip)
            #expect(!stdSummary.entries.contains(where: { $0.path.contains(".DS_Store") || $0.path.contains("__MACOSX") || $0.path.contains("._keep.txt") }))
            #expect(stdSummary.entries.contains(where: { $0.path.hasSuffix("keep.txt") }))

            let aesZip = dir.appendingPathComponent("aes.zip")
            try await engine.createArchive(
                inputs: [folder],
                options: CompressionOptions(outputURL: aesZip, encryption: .aes256, password: "pw1234", excludeMacMetadata: true)
            )
            let aesSummary = try await engine.inspect(archiveURL: aesZip)
            #expect(!aesSummary.entries.contains(where: { $0.path.contains(".DS_Store") || $0.path.contains("__MACOSX") || $0.path.contains("._keep.txt") }))
            #expect(aesSummary.entries.contains(where: { $0.path.hasSuffix("keep.txt") }))
        }
    }

    @Test("Multi-directory inputs work in both standard zip and AES-256")
    func multiDirectoryInputs() async throws {
        try await withTempDir { dir in
            let dirA = dir.appendingPathComponent("FolderA", isDirectory: true)
            let dirB = dir.appendingPathComponent("FolderB", isDirectory: true)
            try writeFile(dirA.appendingPathComponent("one.txt"), content: "1")
            try writeFile(dirB.appendingPathComponent("two.txt"), content: "2")

            let f1 = dirA.appendingPathComponent("one.txt")
            let f2 = dirB.appendingPathComponent("two.txt")

            let stdZip = dir.appendingPathComponent("multi-std.zip")
            try await engine.createArchive(inputs: [f1, f2], options: CompressionOptions(outputURL: stdZip))
            let stdSummary = try await engine.inspect(archiveURL: stdZip)
            #expect(stdSummary.fileCount == 2)

            let aesZip = dir.appendingPathComponent("multi-aes.zip")
            try await engine.createArchive(
                inputs: [f1, f2],
                options: CompressionOptions(outputURL: aesZip, encryption: .aes256, password: "multiPassword")
            )
            let aesSummary = try await engine.inspect(archiveURL: aesZip)
            #expect(aesSummary.fileCount == 2)
            #expect(aesSummary.encryptionKind == .aes256)
        }
    }

    @Test("Selective extraction in both unzip and bsdtar AES-256")
    func selectiveExtraction() async throws {
        try await withTempDir { dir in
            let f1 = dir.appendingPathComponent("wanted [v1].txt")
            let f2 = dir.appendingPathComponent("ignored.txt")
            try writeFile(f1, content: "wanted")
            try writeFile(f2, content: "ignored")

            // Standard zip selective extraction
            let stdZip = dir.appendingPathComponent("sel-std.zip")
            try await engine.createArchive(inputs: [f1, f2], options: CompressionOptions(outputURL: stdZip))
            let outStd = dir.appendingPathComponent("out_std", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: stdZip,
                options: ExtractionOptions(
                    destinationDirectory: outStd,
                    smartEnclosingFolder: false,
                    selectedEntryPaths: ["wanted [v1].txt"]
                )
            )
            #expect(FileManager.default.fileExists(atPath: outStd.appendingPathComponent("wanted [v1].txt").path))
            #expect(!FileManager.default.fileExists(atPath: outStd.appendingPathComponent("ignored.txt").path))

            // AES-256 selective extraction
            let aesZip = dir.appendingPathComponent("sel-aes.zip")
            try await engine.createArchive(
                inputs: [f1, f2],
                options: CompressionOptions(outputURL: aesZip, encryption: .aes256, password: "selPassword")
            )
            let outAES = dir.appendingPathComponent("out_aes", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: aesZip,
                options: ExtractionOptions(
                    destinationDirectory: outAES,
                    smartEnclosingFolder: false,
                    selectedEntryPaths: ["wanted [v1].txt"],
                    password: "selPassword"
                )
            )
            #expect(FileManager.default.fileExists(atPath: outAES.appendingPathComponent("wanted [v1].txt").path))
            #expect(!FileManager.default.fileExists(atPath: outAES.appendingPathComponent("ignored.txt").path))
        }
    }

    @Test("Overwrite policy skip vs overwrite")
    func overwritePolicySkipVsOverwrite() async throws {
        try await withTempDir { dir in
            let src = dir.appendingPathComponent("doc.txt")
            try writeFile(src, content: "ARCHIVE_CONTENT")
            let zipURL = dir.appendingPathComponent("doc.zip")
            try await engine.createArchive(inputs: [src], options: CompressionOptions(outputURL: zipURL))

            let outDir = dir.appendingPathComponent("dest", isDirectory: true)
            let existing = outDir.appendingPathComponent("doc.txt")
            try writeFile(existing, content: "LOCAL_EXISTING")

            // Skip should preserve LOCAL_EXISTING
            _ = try await engine.extractArchive(
                archiveURL: zipURL,
                options: ExtractionOptions(destinationDirectory: outDir, overwritePolicy: .skip, smartEnclosingFolder: false)
            )
            #expect(try String(contentsOf: existing, encoding: .utf8) == "LOCAL_EXISTING")

            // Overwrite should replace with ARCHIVE_CONTENT
            _ = try await engine.extractArchive(
                archiveURL: zipURL,
                options: ExtractionOptions(destinationDirectory: outDir, overwritePolicy: .overwrite, smartEnclosingFolder: false)
            )
            #expect(try String(contentsOf: existing, encoding: .utf8) == "ARCHIVE_CONTENT")
        }
    }

    @Test("Split archive validation with AES-256 and password redaction")
    func splitValidationAndPasswordRedaction() async throws {
        try await withTempDir { dir in
            let src = dir.appendingPathComponent("sample.txt")
            try writeFile(src, content: "hello")
            let zipURL = dir.appendingPathComponent("split-aes.zip")

            await #expect(throws: ArchiveError.splitUnsupportedWithAES) {
                try await engine.createArchive(
                    inputs: [src],
                    options: CompressionOptions(
                        outputURL: zipURL,
                        encryption: .aes256,
                        password: "SuperSecretValue123",
                        splitSize: .mb100
                    )
                )
            }

            let sanitized = PTYProcessRunner.sanitize("Using SuperSecretValue123 now", passwords: ["SuperSecretValue123"])
            #expect(!sanitized.contains("SuperSecretValue123"))
            #expect(sanitized.contains("••••"))
        }
    }

    @Test("Password strength evaluation")
    func passwordStrengthEvaluation() {
        #expect(PasswordStrength.evaluate("").level == .empty)
        #expect(PasswordStrength.evaluate("abc").level == .weak)
        #expect(PasswordStrength.evaluate("abcdefgh").level == .weak)
        #expect(PasswordStrength.evaluate("Abcdefgh1").level == .fair)
        #expect(PasswordStrength.evaluate("Abcdef1234!@").level == .strong)
    }

    @Test("Two-factor password + keyfile encryption with AES-256")
    func keyfileTwoFactorEncryptionAES256() async throws {
        try await withTempDir { dir in
            let payloadFile = dir.appendingPathComponent("vault.txt")
            try writeFile(payloadFile, content: "Two-factor encrypted secret payload!")

            let keyfile = dir.appendingPathComponent("secret.key")
            try writeFile(keyfile, content: "keyfile-entropy-0123456789-abcdef")

            let wrongKeyfile = dir.appendingPathComponent("wrong.key")
            try writeFile(wrongKeyfile, content: "different-keyfile-bytes")

            let zipURL = dir.appendingPathComponent("twofactor.zip")
            try await engine.createArchive(
                inputs: [payloadFile],
                options: CompressionOptions(
                    outputURL: zipURL,
                    level: .balanced,
                    encryption: .aes256,
                    password: "MasterPass#2026",
                    keyfileURL: keyfile
                )
            )

            let summary = try await engine.inspect(archiveURL: zipURL)
            #expect(summary.encryptionKind == .aes256)

            // Fails without keyfile
            let outNoKey = dir.appendingPathComponent("out_no_key", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: zipURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: outNoKey, password: "MasterPass#2026")
                )
            }

            // Fails with wrong keyfile
            let outWrongKey = dir.appendingPathComponent("out_wrong_key", isDirectory: true)
            await #expect(throws: ArchiveError.incorrectPassword) {
                try await engine.extractArchive(
                    archiveURL: zipURL,
                    summary: summary,
                    options: ExtractionOptions(destinationDirectory: outWrongKey, password: "MasterPass#2026", keyfileURL: wrongKeyfile)
                )
            }

            // Succeeds with matching password + keyfile
            let outOK = dir.appendingPathComponent("out_ok", isDirectory: true)
            _ = try await engine.extractArchive(
                archiveURL: zipURL,
                summary: summary,
                options: ExtractionOptions(destinationDirectory: outOK, password: "MasterPass#2026", keyfileURL: keyfile)
            )
            let extracted = try String(contentsOf: outOK.appendingPathComponent("vault.txt"), encoding: .utf8)
            #expect(extracted == "Two-factor encrypted secret payload!")
        }
    }
}
