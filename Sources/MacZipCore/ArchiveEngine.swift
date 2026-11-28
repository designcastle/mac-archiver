import CryptoKit
import Foundation

public struct ArchiveEngine: Sendable {
    public static let zipBinary = "/usr/bin/zip"
    public static let unzipBinary = "/usr/bin/unzip"
    public static let zipInfoBinary = "/usr/bin/zipinfo"
    public static let bsdtarBinary = "/usr/bin/bsdtar"

    public init() {}

    // MARK: - Inspect

    public func inspect(archiveURL: URL) async throws -> ArchiveSummary {
        let path = archiveURL.path
        let fm = FileManager.default
        guard fm.fileExists(atPath: path) else {
            throw ArchiveError.fileNotFound(path)
        }

        let attrs = try fm.attributesOfItem(atPath: path)
        let archiveFileSize = (attrs[.size] as? NSNumber)?.int64Value ?? 0

        let listResult = try await PTYProcessRunner.runDirect(
            executablePath: Self.zipInfoBinary,
            arguments: ["-lT", path]
        )

        let combined = listResult.stdout + "\n" + listResult.stderr
        if combined.localizedCaseInsensitiveContains("empty zipfile") {
            return ArchiveSummary(archiveURL: archiveURL, archiveFileSize: archiveFileSize, entries: [])
        }

        if listResult.exitCode == 0 || !listResult.stdout.isEmpty {
            let parsed = parseZipInfoList(listResult.stdout)
            if !parsed.isEmpty || listResult.exitCode == 0 {
                let aesStrength = await detectAESStrengthIfNeeded(archiveURL: archiveURL, entries: parsed)
                let resolvedEntries = applyAESStrength(aesStrength, to: parsed)
                return ArchiveSummary(archiveURL: archiveURL, archiveFileSize: archiveFileSize, entries: resolvedEntries)
            }
        }

        // Fallback to bsdtar -tvf if zipinfo failed to list entries.
        let tarResult = try await PTYProcessRunner.runDirect(
            executablePath: Self.bsdtarBinary,
            arguments: ["-tvf", path]
        )
        guard tarResult.exitCode == 0 else {
            let err = listResult.stderr.isEmpty ? tarResult.stderr : listResult.stderr
            throw ArchiveError.parseFailed(err.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let fallbackEntries = parseBsdtarList(tarResult.stdout)
        return ArchiveSummary(archiveURL: archiveURL, archiveFileSize: archiveFileSize, entries: fallbackEntries)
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

        if options.encryption == .aes256 && options.splitSize != .off {
            throw ArchiveError.splitUnsupportedWithAES
        }

        let effectivePassword: String
        if options.encryption.requiresPassword {
            effectivePassword = try Self.deriveEffectivePassword(password: options.password, keyfileURL: options.keyfileURL)
        } else {
            effectivePassword = ""
        }

        var resolvedOptions = options
        resolvedOptions.password = effectivePassword

        let outputURL = options.outputURL.standardizedFileURL
        let destinationDir = outputURL.deletingLastPathComponent()
        try fm.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        removeExistingArchiveArtifacts(at: outputURL)

        let groups = groupByParentDirectory(normalizedInputs)

        switch options.encryption {
        case .aes256:
            try await createAES256Archive(
                groups: groups,
                outputURL: outputURL,
                options: resolvedOptions,
                onEvent: onEvent
            )
        case .none, .zipCrypto:
            try await createStandardOrZipCryptoArchive(
                groups: groups,
                allInputs: normalizedInputs,
                outputURL: outputURL,
                options: resolvedOptions,
                onEvent: onEvent
            )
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
        let fm = FileManager.default
        guard fm.fileExists(atPath: archiveURL.path) else {
            throw ArchiveError.fileNotFound(archiveURL.path)
        }

        let resolvedSummary: ArchiveSummary
        if let summary {
            resolvedSummary = summary
        } else {
            resolvedSummary = try await inspect(archiveURL: archiveURL)
        }

        if resolvedSummary.encryptionKind.isEncrypted && (options.password ?? "").isEmpty && options.keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let effectivePassword: String?
        if resolvedSummary.encryptionKind.isEncrypted {
            effectivePassword = try Self.deriveEffectivePassword(password: options.password ?? "", keyfileURL: options.keyfileURL)
        } else {
            effectivePassword = nil
        }

        var targetDir = options.destinationDirectory.standardizedFileURL
        let usedEnclosingFolder = options.smartEnclosingFolder && resolvedSummary.hasMultipleTopLevelItems
        if usedEnclosingFolder {
            let folderName = archiveURL.deletingPathExtension().lastPathComponent
            if !folderName.isEmpty {
                targetDir = targetDir.appendingPathComponent(folderName, isDirectory: true)
            }
        }

        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)

        let selected = (options.selectedEntryPaths ?? []).filter { !$0.isEmpty }
        let totalExpected = max(1, selected.isEmpty ? resolvedSummary.entries.count : selected.count)
        let processedCounter = ProgressLineCounter(total: totalExpected)

        let command: PTYCommand
        if resolvedSummary.encryptionKind.isAES {
            var args = ["-xvf", archiveURL.path, "-C", targetDir.path]
            if options.overwritePolicy == .skip {
                args.append("-k")
            }
            if !selected.isEmpty {
                args.append("--")
                args.append(contentsOf: selected.map { escapeUnzipPattern($0) })
            }
            let display = formatDisplayCommand(executable: Self.bsdtarBinary, arguments: args)
            let passwords = resolvedSummary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : []
            command = PTYCommand(
                executablePath: Self.bsdtarBinary,
                arguments: args,
                displayCommand: display,
                passwords: passwords,
                failOnExtraPrompt: true
            )
        } else {
            var args = [options.overwritePolicy == .overwrite ? "-o" : "-n", archiveURL.path]
            if !selected.isEmpty {
                args.append(contentsOf: selected.map { escapeUnzipPattern($0) })
            }
            args.append(contentsOf: ["-d", targetDir.path])
            let display = formatDisplayCommand(executable: Self.unzipBinary, arguments: args)
            let passwords = resolvedSummary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : []
            command = PTYCommand(
                executablePath: Self.unzipBinary,
                arguments: args,
                displayCommand: display,
                passwords: passwords,
                failOnExtraPrompt: true
            )
        }

        onEvent(.commandStarted(command.displayCommand))
        onEvent(.progress(0.05, "Extracting…"))

        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
            let fraction = processedCounter.advanceAndEstimate(line: line)
            if let fraction {
                onEvent(.progress(fraction, line))
            }
        }

        try evaluatePTYResult(result)
        onEvent(.progress(1.0, "Extraction complete"))

        if !usedEnclosingFolder && selected.isEmpty && resolvedSummary.topLevelItems.count == 1 {
            let singleURL = targetDir.appendingPathComponent(resolvedSummary.topLevelItems[0])
            if fm.fileExists(atPath: singleURL.path) {
                return singleURL
            }
        }
        return targetDir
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
            resolvedSummary = try await inspect(archiveURL: archiveURL)
        }

        if resolvedSummary.encryptionKind.isEncrypted && (password ?? "").isEmpty && keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let effectivePassword: String?
        if resolvedSummary.encryptionKind.isEncrypted {
            effectivePassword = try Self.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
        } else {
            effectivePassword = nil
        }

        let command: PTYCommand
        if resolvedSummary.encryptionKind.isAES {
            let args = ["-xOf", archiveURL.path]
            let display = formatDisplayCommand(executable: Self.bsdtarBinary, arguments: args) + " >/dev/null"
            command = PTYCommand(
                executablePath: Self.bsdtarBinary,
                arguments: args,
                displayCommand: display,
                passwords: resolvedSummary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : [],
                failOnExtraPrompt: true,
                redirectStdoutToDevNull: true
            )
        } else {
            let args = ["-t", archiveURL.path]
            let display = formatDisplayCommand(executable: Self.unzipBinary, arguments: args)
            command = PTYCommand(
                executablePath: Self.unzipBinary,
                arguments: args,
                displayCommand: display,
                passwords: resolvedSummary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : [],
                failOnExtraPrompt: true
            )
        }

        onEvent(.commandStarted(command.displayCommand))
        onEvent(.progress(0.15, "Verifying archive integrity…"))

        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }

        try evaluatePTYResult(result)
        onEvent(.progress(1.0, "Verification passed"))

        let count = resolvedSummary.fileCount > 0 ? resolvedSummary.fileCount : resolvedSummary.entries.count
        return TestIntegrityResult(
            passed: true,
            entriesChecked: count,
            message: "Verified \(count) \(count == 1 ? "item" : "items") with no errors detected."
        )
    }

    // MARK: - Private Creation Helpers

    private func createAES256Archive(
        groups: [(parent: URL, items: [URL])],
        outputURL: URL,
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        let compressionOption: String
        if options.level == .store {
            compressionOption = "zip:compression=store,zip:encryption=aes256"
        } else {
            compressionOption = "zip:compression=deflate,zip:compression-level=\(options.level.rawValue),zip:encryption=aes256"
        }

        var args = [
            "-cvf", outputURL.path,
            "--format", "zip",
            "--options", compressionOption
        ]

        if options.excludeMacMetadata {
            args.append("--no-mac-metadata")
            for pattern in [".DS_Store", "*/.DS_Store", "__MACOSX", "__MACOSX/*", "*/__MACOSX/*", "._*", "*/._*"] {
                args.append(contentsOf: ["--exclude", pattern])
            }
        }

        if !options.preserveSymlinks {
            args.append("-L")
        }

        for group in groups {
            args.append(contentsOf: ["-C", group.parent.path])
            for item in group.items {
                args.append(item.lastPathComponent)
            }
        }

        let display = formatDisplayCommand(executable: Self.bsdtarBinary, arguments: args)
        let command = PTYCommand(
            executablePath: Self.bsdtarBinary,
            arguments: args,
            displayCommand: display,
            passwords: [options.password],
            failOnExtraPrompt: false
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.1, "Encrypting & compressing with AES-256…"))

        let counter = ProgressLineCounter(total: max(1, groups.reduce(0) { $0 + $1.items.count }))
        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
            if let fraction = counter.advanceAndEstimate(line: line) {
                onEvent(.progress(fraction, line))
            }
        }

        try evaluatePTYResult(result)
    }

    private func createStandardOrZipCryptoArchive(
        groups: [(parent: URL, items: [URL])],
        allInputs: [URL],
        outputURL: URL,
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        let fm = FileManager.default

        if groups.count > 1, let splitFlag = options.splitSize.zipFlagValue {
            // Split archives cannot be updated incrementally, so stage in a temporary directory.
            let stageDir = fm.temporaryDirectory.appendingPathComponent("MacZipStage-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: stageDir) }

            var stagedNames: [String] = []
            for item in allInputs {
                let dest = stageDir.appendingPathComponent(item.lastPathComponent)
                if fm.fileExists(atPath: dest.path) {
                    try fm.removeItem(at: dest)
                }
                do {
                    try fm.linkItem(at: item, to: dest)
                } catch {
                    try fm.copyItem(at: item, to: dest)
                }
                stagedNames.append(item.lastPathComponent)
            }

            try await runSingleZipBatch(
                workingDirectory: stageDir,
                relativeNames: stagedNames,
                outputURL: outputURL,
                splitFlag: splitFlag,
                options: options,
                onEvent: onEvent
            )
            return
        }

        for (index, group) in groups.enumerated() {
            let names = group.items.map(\.lastPathComponent)
            try await runSingleZipBatch(
                workingDirectory: group.parent,
                relativeNames: names,
                outputURL: outputURL,
                splitFlag: index == 0 ? options.splitSize.zipFlagValue : nil,
                options: options,
                onEvent: onEvent
            )
        }
    }

    private func runSingleZipBatch(
        workingDirectory: URL,
        relativeNames: [String],
        outputURL: URL,
        splitFlag: String?,
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        var args: [String] = ["-r", "-\(options.level.rawValue)"]
        if options.preserveSymlinks {
            args.append("-y")
        }
        if options.encryption == .zipCrypto {
            args.append("-e")
        }
        if let splitFlag {
            args.append(contentsOf: ["-s", splitFlag])
        }
        args.append(outputURL.path)
        args.append(contentsOf: relativeNames)
        if options.excludeMacMetadata {
            args.append(contentsOf: ["-x", "*.DS_Store", "*/.DS_Store", "__MACOSX/*", "*/__MACOSX/*", "._*", "*/._*"])
        }

        let display = formatDisplayCommand(
            executable: Self.zipBinary,
            arguments: args,
            workingDirectory: workingDirectory
        )
        let passwords = options.encryption == .zipCrypto ? [options.password, options.password] : []
        let command = PTYCommand(
            executablePath: Self.zipBinary,
            arguments: args,
            workingDirectory: workingDirectory,
            displayCommand: display,
            passwords: passwords,
            failOnExtraPrompt: false
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.1, "Compressing…"))

        let counter = ProgressLineCounter(total: max(1, relativeNames.count))
        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
            if let fraction = counter.advanceAndEstimate(line: line) {
                onEvent(.progress(fraction, line))
            }
        }

        try evaluatePTYResult(result)
    }

    // MARK: - Helpers & Parsers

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

    private func evaluatePTYResult(_ result: PTYRunResult) throws {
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
                || lower.contains("unsupported compression method") == false && lower.contains("passphrase") && lower.contains("failed") {
                throw ArchiveError.incorrectPassword
            }
            let tail = result.output
                .split(separator: "\n")
                .suffix(6)
                .joined(separator: "\n")
            throw ArchiveError.processFailed(exitCode: result.exitCode, message: tail)
        }
    }

    private func detectAESStrengthIfNeeded(archiveURL: URL, entries: [ArchiveEntry]) async -> ArchiveEncryptionKind? {
        guard entries.contains(where: { $0.isEncrypted && $0.compressionMethod.lowercased() == "u099" }) else {
            return nil
        }

        guard let verbose = try? await PTYProcessRunner.runDirect(
            executablePath: Self.zipInfoBinary,
            arguments: ["-v", archiveURL.path]
        ), verbose.exitCode == 0 else {
            return .aes256
        }

        let lines = verbose.stdout.components(separatedBy: .newlines)
        for (idx, line) in lines.enumerated() {
            if line.contains("0x9901") {
                // Next line typically holds the 7 hex bytes: "01 00 41 45 03 08 00"
                let candidate = idx + 1 < lines.count ? lines[idx + 1] : line
                let hexBytes = candidate
                    .split(whereSeparator: { $0.isWhitespace })
                    .map(String.init)
                    .filter { $0.count == 2 && UInt8($0, radix: 16) != nil }
                if hexBytes.count >= 5 {
                    switch hexBytes[4] {
                    case "01": return .aes128
                    case "02": return .aes192
                    case "03": return .aes256
                    default: break
                    }
                }
            }
        }
        return .aes256
    }

    private func applyAESStrength(_ strength: ArchiveEncryptionKind?, to entries: [ArchiveEntry]) -> [ArchiveEntry] {
        guard let strength else { return entries }
        return entries.map { entry in
            guard entry.isEncrypted && entry.compressionMethod.lowercased() == "u099" else {
                return entry
            }
            return ArchiveEntry(
                path: entry.path,
                isDirectory: entry.isDirectory,
                uncompressedSize: entry.uncompressedSize,
                compressedSize: entry.compressedSize,
                compressionMethod: entry.compressionMethod,
                modifiedDate: entry.modifiedDate,
                permissions: entry.permissions,
                isEncrypted: true,
                encryptionKind: strength
            )
        }
    }

    private func parseZipInfoList(_ output: String) -> [ArchiveEntry] {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd.HHmmss"

        var entries: [ArchiveEntry] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            if let entry = parseZipInfoEntryLine(line, dateFormatter: formatter) {
                entries.append(entry)
            }
        }
        return entries
    }

    private func parseZipInfoEntryLine(_ line: String, dateFormatter: DateFormatter) -> ArchiveEntry? {
        guard let firstChar = line.first,
              firstChar == "-" || firstChar == "d" || firstChar == "l" else {
            return nil
        }

        // Consume first 8 whitespace-separated tokens, keeping index into original string.
        var tokens: [String] = []
        var idx = line.startIndex
        let end = line.endIndex

        while tokens.count < 8 && idx < end {
            while idx < end && line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            guard idx < end else { break }
            let tokenStart = idx
            while idx < end && !line[idx].isWhitespace {
                idx = line.index(after: idx)
            }
            tokens.append(String(line[tokenStart..<idx]))
        }

        guard tokens.count == 8, idx < end else { return nil }
        // Advance past the single separator space after timestamp token.
        if line[idx].isWhitespace {
            idx = line.index(after: idx)
        }
        guard idx < end else { return nil }

        let path = String(line[idx..<end])
        guard !path.isEmpty else { return nil }

        let permissions = tokens[0]
        guard let uncompressed = Int64(tokens[3]),
              let compressed = Int64(tokens[5]) else {
            return nil
        }

        let flags = tokens[4]
        let method = tokens[6]
        let timestampToken = tokens[7]
        let modifiedDate = dateFormatter.date(from: timestampToken)

        let isDirectory = permissions.hasPrefix("d") || path.hasSuffix("/")
        let isEncrypted = flags.first?.isUppercase ?? false

        let kind: ArchiveEncryptionKind
        if isEncrypted {
            kind = method.lowercased() == "u099" ? .aes256 : .zipCrypto
        } else {
            kind = .none
        }

        return ArchiveEntry(
            path: path,
            isDirectory: isDirectory,
            uncompressedSize: uncompressed,
            compressedSize: compressed,
            compressionMethod: method,
            modifiedDate: modifiedDate,
            permissions: permissions,
            isEncrypted: isEncrypted,
            encryptionKind: kind
        )
    }

    private func parseBsdtarList(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            guard let first = line.first, first == "-" || first == "d" || first == "l" else {
                continue
            }
            // ls -l style: perms links owner group size month day time/year name
            var tokens: [String] = []
            var idx = line.startIndex
            let end = line.endIndex
            while tokens.count < 8 && idx < end {
                while idx < end && line[idx].isWhitespace { idx = line.index(after: idx) }
                guard idx < end else { break }
                let start = idx
                while idx < end && !line[idx].isWhitespace { idx = line.index(after: idx) }
                tokens.append(String(line[start..<idx]))
            }
            guard tokens.count == 8, idx < end else { continue }
            while idx < end && line[idx].isWhitespace { idx = line.index(after: idx) }
            guard idx < end else { continue }
            let path = String(line[idx..<end])
            let perms = tokens[0]
            let size = Int64(tokens[4]) ?? 0
            let isDir = perms.hasPrefix("d") || path.hasSuffix("/")
            entries.append(ArchiveEntry(
                path: path,
                isDirectory: isDir,
                uncompressedSize: size,
                compressedSize: size,
                compressionMethod: "unknown",
                modifiedDate: nil,
                permissions: perms,
                isEncrypted: false,
                encryptionKind: .none
            ))
        }
        return entries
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

    private func groupByParentDirectory(_ urls: [URL]) -> [(parent: URL, items: [URL])] {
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

    private func removeExistingArchiveArtifacts(at outputURL: URL) {
        let fm = FileManager.default
        if fm.fileExists(atPath: outputURL.path) {
            try? fm.removeItem(at: outputURL)
        }
        let baseNoExt = outputURL.deletingPathExtension().path
        for i in 1...99 {
            let partPath = String(format: "%@.z%02d", baseNoExt, i)
            if fm.fileExists(atPath: partPath) {
                try? fm.removeItem(atPath: partPath)
            } else if i > 1 {
                break
            }
        }
    }

    private func escapeUnzipPattern(_ path: String) -> String {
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

    private func formatDisplayCommand(executable: String, arguments: [String], workingDirectory: URL? = nil) -> String {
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
}

private final class ProgressLineCounter: @unchecked Sendable {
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
            let ratio = min(0.95, 0.1 + 0.85 * (Double(current) / Double(total)))
            return ratio
        }
        return nil
    }
}
