import CryptoKit
import Foundation

public struct ArchiveEngine: Sendable {
    public let toolRegistry: ToolRegistry

    public init(toolRegistry: ToolRegistry = ToolRegistry()) {
        self.toolRegistry = toolRegistry
    }

    // MARK: - Inspect

    public func inspect(
        archiveURL: URL,
        password: String? = nil,
        keyfileURL: URL? = nil
    ) async throws -> ArchiveSummary {
        let fm = FileManager.default
        guard fm.fileExists(atPath: archiveURL.path) else {
            throw ArchiveError.fileNotFound(archiveURL.path)
        }

        let attrs = try fm.attributesOfItem(atPath: archiveURL.path)
        let archiveFileSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0
        let format = ArchiveFormat.detect(url: archiveURL) ?? .zip
        let tools = toolRegistry.snapshot()

        switch format {
        case .zip:
            return try await ZipBackend.inspect(archiveURL: archiveURL, archiveFileSize: archiveFileSize)
        case .appleArchive, .appleEncryptedArchive:
            return try await AppleArchiveBackend.inspect(
                archiveURL: archiveURL,
                format: format,
                archiveFileSize: archiveFileSize,
                password: password,
                keyfileURL: keyfileURL
            )
        case .sevenZip:
            return try await SevenZipBackend.inspect(
                archiveURL: archiveURL,
                archiveFileSize: archiveFileSize,
                tools: tools,
                password: password,
                keyfileURL: keyfileURL
            )
        case .rar:
            return try await RarBackend.inspect(
                archiveURL: archiveURL,
                archiveFileSize: archiveFileSize,
                tools: tools,
                password: password,
                keyfileURL: keyfileURL
            )
        case .tar, .tarGz, .tarBz2, .tarXz, .tarZst, .gzip, .bzip2, .iso, .cpio, .xar:
            return try await BsdtarBackend.inspect(
                archiveURL: archiveURL,
                format: format,
                archiveFileSize: archiveFileSize
            )
        }
    }

    // MARK: - Create Archive

    @discardableResult
    public func createArchive(
        inputs: [URL],
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void = { _ in }
    ) async throws -> URL {
        let fm = FileManager.default
        let normalizedInputs = deduplicateURLs(inputs)
        guard !normalizedInputs.isEmpty else {
            throw ArchiveError.emptyInput
        }

        for url in normalizedInputs {
            guard fm.fileExists(atPath: url.path) else {
                throw ArchiveError.fileNotFound(url.path)
            }
        }

        if options.encryption.requiresPassword && options.password.isEmpty && options.keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let outputURL = options.outputURL.standardizedFileURL
        try fm.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        removeExistingArchiveArtifacts(at: outputURL)

        var resolvedOptions = options
        resolvedOptions.outputURL = outputURL
        let tools = toolRegistry.snapshot()

        switch options.format {
        case .zip:
            try await ZipBackend.create(inputs: normalizedInputs, options: resolvedOptions, onEvent: onEvent)
        case .appleArchive, .appleEncryptedArchive:
            try await AppleArchiveBackend.create(inputs: normalizedInputs, options: resolvedOptions, onEvent: onEvent)
        case .sevenZip:
            try await SevenZipBackend.create(inputs: normalizedInputs, options: resolvedOptions, tools: tools, onEvent: onEvent)
        case .rar:
            try await RarBackend.create(inputs: normalizedInputs, options: resolvedOptions, tools: tools, onEvent: onEvent)
        case .tar, .tarGz, .tarBz2, .tarXz, .tarZst, .gzip, .bzip2:
            try await BsdtarBackend.create(inputs: normalizedInputs, options: resolvedOptions, onEvent: onEvent)
        case .iso, .cpio, .xar:
            throw ArchiveError.unsupportedOperation("\(options.format.displayName) is extract-only.")
        }

        onEvent(.progress(1.0, "Archive created"))
        return outputURL
    }

    // MARK: - Extract Archive

    public func extractArchive(
        archiveURL: URL,
        summary: ArchiveSummary? = nil,
        options: ExtractionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void = { _ in }
    ) async throws -> URL {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else {
            throw ArchiveError.fileNotFound(archiveURL.path)
        }

        let resolvedSummary: ArchiveSummary
        if let summary {
            resolvedSummary = summary
        } else {
            resolvedSummary = try await inspect(archiveURL: archiveURL, password: options.password, keyfileURL: options.keyfileURL)
        }

        let tools = toolRegistry.snapshot()

        switch resolvedSummary.format {
        case .zip:
            return try await ZipBackend.extract(archiveURL: archiveURL, summary: resolvedSummary, options: options, onEvent: onEvent)
        case .appleArchive, .appleEncryptedArchive:
            return try await AppleArchiveBackend.extract(archiveURL: archiveURL, summary: resolvedSummary, options: options, onEvent: onEvent)
        case .sevenZip:
            return try await SevenZipBackend.extract(archiveURL: archiveURL, summary: resolvedSummary, options: options, tools: tools, onEvent: onEvent)
        case .rar:
            return try await RarBackend.extract(archiveURL: archiveURL, summary: resolvedSummary, options: options, tools: tools, onEvent: onEvent)
        case .tar, .tarGz, .tarBz2, .tarXz, .tarZst, .gzip, .bzip2, .iso, .cpio, .xar:
            return try await BsdtarBackend.extract(archiveURL: archiveURL, summary: resolvedSummary, options: options, onEvent: onEvent)
        }
    }

    // MARK: - Test Integrity

    public func testArchive(
        archiveURL: URL,
        summary: ArchiveSummary? = nil,
        password: String? = nil,
        keyfileURL: URL? = nil,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void = { _ in }
    ) async throws -> TestIntegrityResult {
        guard FileManager.default.fileExists(atPath: archiveURL.path) else {
            throw ArchiveError.fileNotFound(archiveURL.path)
        }

        let resolvedSummary: ArchiveSummary
        if let summary {
            resolvedSummary = summary
        } else {
            resolvedSummary = try await inspect(archiveURL: archiveURL, password: password, keyfileURL: keyfileURL)
        }

        let tools = toolRegistry.snapshot()

        switch resolvedSummary.format {
        case .zip:
            return try await ZipBackend.test(archiveURL: archiveURL, summary: resolvedSummary, password: password, keyfileURL: keyfileURL, onEvent: onEvent)
        case .appleArchive, .appleEncryptedArchive:
            return try await AppleArchiveBackend.test(archiveURL: archiveURL, summary: resolvedSummary, password: password, keyfileURL: keyfileURL, onEvent: onEvent)
        case .sevenZip:
            return try await SevenZipBackend.test(archiveURL: archiveURL, summary: resolvedSummary, password: password, keyfileURL: keyfileURL, tools: tools, onEvent: onEvent)
        case .rar:
            return try await RarBackend.test(archiveURL: archiveURL, summary: resolvedSummary, password: password, keyfileURL: keyfileURL, tools: tools, onEvent: onEvent)
        case .tar, .tarGz, .tarBz2, .tarXz, .tarZst, .gzip, .bzip2, .iso, .cpio, .xar:
            return try await BsdtarBackend.test(archiveURL: archiveURL, summary: resolvedSummary, onEvent: onEvent)
        }
    }

    // MARK: - Shared Helpers

    public static func deriveEffectivePassword(password: String, keyfileURL: URL?) throws -> String {
        guard let keyfileURL else {
            return password
        }
        let path = keyfileURL.standardizedFileURL.path
        guard FileManager.default.fileExists(atPath: path) else {
            throw ArchiveError.fileNotFound(path)
        }
        let handle = try FileHandle(forReadingFrom: keyfileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 65_536) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        let hexDigest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        if password.isEmpty {
            return hexDigest
        }
        return "\(password)::\(hexDigest)"
    }

    static func resolveExtractionTarget(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions
    ) throws -> (targetDir: URL, usedEnclosingFolder: Bool) {
        var targetDir = options.destinationDirectory.standardizedFileURL
        let usedEnclosingFolder = options.smartEnclosingFolder && summary.hasMultipleTopLevelItems
        if usedEnclosingFolder {
            let folderName = enclosingFolderName(for: archiveURL)
            if !folderName.isEmpty {
                targetDir = targetDir.appendingPathComponent(folderName, isDirectory: true)
            }
        }
        try FileManager.default.createDirectory(at: targetDir, withIntermediateDirectories: true)
        return (targetDir, usedEnclosingFolder)
    }

    static func enclosingFolderName(for archiveURL: URL) -> String {
        let name = archiveURL.lastPathComponent
        let lower = name.lowercased()
        for ext in [".tar.zst", ".tar.gz", ".tar.xz", ".tar.bz2", ".tar.bz"] where lower.hasSuffix(ext) {
            return String(name.dropLast(ext.count))
        }
        return archiveURL.deletingPathExtension().lastPathComponent
    }

    static func resolveRevealURL(
        targetDir: URL,
        summary: ArchiveSummary,
        usedEnclosingFolder: Bool,
        selected: [String]
    ) -> URL {
        if !usedEnclosingFolder && selected.isEmpty && summary.topLevelItems.count == 1 {
            let singleURL = targetDir.appendingPathComponent(summary.topLevelItems[0])
            if FileManager.default.fileExists(atPath: singleURL.path) {
                return singleURL
            }
        }
        return targetDir
    }

    static func evaluatePTYResult(_ result: PTYRunResult) throws {
        if result.wasCancelled {
            throw ArchiveError.cancelled
        }
        if result.detectedWrongPassword {
            throw ArchiveError.incorrectPassword
        }

        let lower = result.output.lowercased()
        if result.exitCode != 0 {
            if lower.contains("incorrect password")
                || lower.contains("password incorrect")
                || lower.contains("incorrect passphrase")
                || lower.contains("wrong password")
                || lower.contains("data error in encrypted file")
                || lower.contains("crc failed in encrypted file")
                || lower.contains("can not open encrypted archive") {
                throw ArchiveError.incorrectPassword
            }
            let tail = result.output
                .split(separator: "\n")
                .suffix(6)
                .joined(separator: "\n")
            throw ArchiveError.processFailed(exitCode: result.exitCode, message: tail)
        }
    }

    static func groupByParentDirectory(_ urls: [URL]) -> [(parent: URL, items: [URL])] {
        var order: [String] = []
        var grouped: [String: (parent: URL, items: [URL])] = [:]

        for url in urls {
            let parent = url.deletingLastPathComponent().standardizedFileURL
            let key = parent.path
            if grouped[key] == nil {
                order.append(key)
                grouped[key] = (parent, [url])
            } else {
                grouped[key]?.items.append(url)
            }
        }
        return order.compactMap { grouped[$0] }
    }

    static func escapeGlobPattern(_ path: String) -> String {
        var escaped = ""
        for ch in path {
            switch ch {
            case "[", "]", "*", "?":
                escaped.append("\\")
                escaped.append(ch)
            default:
                escaped.append(ch)
            }
        }
        return escaped
    }

    static func formatDisplayCommand(executable: String, arguments: [String], workingDirectory: URL? = nil) -> String {
        let quoted = ([executable] + arguments).map { arg -> String in
            if arg.contains(" ") || arg.contains("\"") || arg.contains("'") || arg.contains("*") || arg.contains("(") || arg.contains(")") {
                let escaped = arg.replacingOccurrences(of: "'", with: "'\\''")
                return "'\(escaped)'"
            }
            return arg
        }.joined(separator: " ")

        if let workingDirectory {
            let escapedDir = workingDirectory.path.replacingOccurrences(of: "'", with: "'\\''")
            return "(cd '\(escapedDir)' && \(quoted))"
        }
        return quoted
    }

    private func deduplicateURLs(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        var result: [URL] = []
        for url in urls {
            let standardized = url.standardizedFileURL
            if seen.insert(standardized.path).inserted {
                result.append(standardized)
            }
        }
        return result
    }

    private func removeExistingArchiveArtifacts(at outputURL: URL) {
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) {
            try? fm.removeItem(at: outputURL)
        }
        let baseNoExt = outputURL.deletingPathExtension().path
        for i in 1...99 {
            let zipPart = String(format: "%@.z%02d", baseNoExt, i)
            let sevenZipPart = String(format: "%@.%03d", outputURL.path, i)
            if fm.fileExists(atPath: zipPart) {
                try? fm.removeItem(atPath: zipPart)
            }
            if fm.fileExists(atPath: sevenZipPart) {
                try? fm.removeItem(atPath: sevenZipPart)
            }
            if i > 1 && !fm.fileExists(atPath: zipPart) && !fm.fileExists(atPath: sevenZipPart) {
                break
            }
        }
    }
}

final class ProgressLineCounter: @unchecked Sendable {
    private let lock = NSLock()
    private let total: Int
    private var seen = 0

    init(total: Int) {
        self.total = max(1, total)
    }

    func advanceAndEstimate(line: String) -> Double? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("adding:") || lower.hasPrefix("inflating:") || lower.hasPrefix("extracting:") || lower.hasPrefix("creating:") || lower.hasPrefix("a ") || lower.hasPrefix("x ") {
            lock.lock()
            seen += 1
            let current = seen
            lock.unlock()
            return min(0.95, 0.1 + 0.85 * (Double(current) / Double(total)))
        }
        return nil
    }
}
