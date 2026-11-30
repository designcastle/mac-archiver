import Foundation

enum ZipBackend {
    static let zipBinary = "/usr/bin/zip"
    static let unzipBinary = "/usr/bin/unzip"
    static let zipInfoBinary = "/usr/bin/zipinfo"
    static let bsdtarBinary = "/usr/bin/bsdtar"

    static func inspect(archiveURL: URL, archiveFileSize: Int64) async throws -> ArchiveSummary {
        let path = archiveURL.path
        let listResult = try await PTYProcessRunner.runDirect(
            executablePath: zipInfoBinary,
            arguments: ["-lT", path]
        )

        let combined = listResult.stdout + "\n" + listResult.stderr
        if combined.localizedCaseInsensitiveContains("empty zipfile") {
            return ArchiveSummary(archiveURL: archiveURL, format: .zip, archiveFileSize: archiveFileSize, entries: [])
        }

        if listResult.exitCode == 0 || !listResult.stdout.isEmpty {
            let parsed = parseZipInfoList(listResult.stdout)
            if !parsed.isEmpty || listResult.exitCode == 0 {
                let aesStrength = await detectAESStrengthIfNeeded(archiveURL: archiveURL, entries: parsed)
                let resolvedEntries = applyAESStrength(aesStrength, to: parsed)
                return ArchiveSummary(archiveURL: archiveURL, format: .zip, archiveFileSize: archiveFileSize, entries: resolvedEntries)
            }
        }

        return try await BsdtarBackend.inspect(archiveURL: archiveURL, format: .zip, archiveFileSize: archiveFileSize)
    }

    static func create(
        inputs: [URL],
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        if options.encryption == .aes256 && options.splitSize != .off {
            throw ArchiveError.splitUnsupportedWithAES
        }

        let effectivePassword: String
        if options.encryption.requiresPassword {
            effectivePassword = try ArchiveEngine.deriveEffectivePassword(password: options.password, keyfileURL: options.keyfileURL)
        } else {
            effectivePassword = ""
        }

        var resolvedOptions = options
        resolvedOptions.password = effectivePassword

        let groups = ArchiveEngine.groupByParentDirectory(inputs)

        switch options.encryption {
        case .aes256:
            try await createAES256Archive(
                groups: groups,
                outputURL: options.outputURL,
                options: resolvedOptions,
                onEvent: onEvent
            )
        case .none, .zipCrypto:
            try await createStandardOrZipCryptoArchive(
                groups: groups,
                allInputs: inputs,
                outputURL: options.outputURL,
                options: resolvedOptions,
                onEvent: onEvent
            )
        }
    }

    static func extract(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> URL {
        if summary.encryptionKind.isEncrypted && (options.password ?? "").isEmpty && options.keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let effectivePassword: String?
        if summary.encryptionKind.isEncrypted {
            effectivePassword = try ArchiveEngine.deriveEffectivePassword(password: options.password ?? "", keyfileURL: options.keyfileURL)
        } else {
            effectivePassword = nil
        }

        let (targetDir, usedEnclosingFolder) = try ArchiveEngine.resolveExtractionTarget(
            archiveURL: archiveURL,
            summary: summary,
            options: options
        )

        let selected = (options.selectedEntryPaths ?? []).filter { !$0.isEmpty }
        let totalExpected = max(1, selected.isEmpty ? summary.entries.count : selected.count)
        let counter = ProgressLineCounter(total: totalExpected)

        let command: PTYCommand
        if summary.encryptionKind.isAES {
            var args = ["-xvf", archiveURL.path, "-C", targetDir.path]
            if options.overwritePolicy == .skip {
                args.append("-k")
            }
            if !selected.isEmpty {
                args.append("--")
                args.append(contentsOf: selected.map { ArchiveEngine.escapeGlobPattern($0) })
            }
            let display = ArchiveEngine.formatDisplayCommand(executable: bsdtarBinary, arguments: args)
            let passwords = summary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : []
            command = PTYCommand(
                executablePath: bsdtarBinary,
                arguments: args,
                displayCommand: display,
                passwords: passwords,
                failOnExtraPrompt: true
            )
        } else {
            var args = [options.overwritePolicy == .overwrite ? "-o" : "-n", archiveURL.path]
            if !selected.isEmpty {
                args.append(contentsOf: selected.map { ArchiveEngine.escapeGlobPattern($0) })
            }
            args.append(contentsOf: ["-d", targetDir.path])
            let display = ArchiveEngine.formatDisplayCommand(executable: unzipBinary, arguments: args)
            let passwords = summary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : []
            command = PTYCommand(
                executablePath: unzipBinary,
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
            if let fraction = counter.advanceAndEstimate(line: line) {
                onEvent(.progress(fraction, line))
            }
        }

        try ArchiveEngine.evaluatePTYResult(result)
        onEvent(.progress(1.0, "Extraction complete"))

        return ArchiveEngine.resolveRevealURL(
            targetDir: targetDir,
            summary: summary,
            usedEnclosingFolder: usedEnclosingFolder,
            selected: selected
        )
    }

    static func test(
        archiveURL: URL,
        summary: ArchiveSummary,
        password: String?,
        keyfileURL: URL?,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> TestIntegrityResult {
        if summary.encryptionKind.isEncrypted && (password ?? "").isEmpty && keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let effectivePassword: String?
        if summary.encryptionKind.isEncrypted {
            effectivePassword = try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
        } else {
            effectivePassword = nil
        }

        let command: PTYCommand
        if summary.encryptionKind.isAES {
            let args = ["-xOf", archiveURL.path]
            let display = ArchiveEngine.formatDisplayCommand(executable: bsdtarBinary, arguments: args) + " >/dev/null"
            command = PTYCommand(
                executablePath: bsdtarBinary,
                arguments: args,
                displayCommand: display,
                passwords: summary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : [],
                failOnExtraPrompt: true,
                redirectStdoutToDevNull: true
            )
        } else {
            let args = ["-t", archiveURL.path]
            let display = ArchiveEngine.formatDisplayCommand(executable: unzipBinary, arguments: args)
            command = PTYCommand(
                executablePath: unzipBinary,
                arguments: args,
                displayCommand: display,
                passwords: summary.encryptionKind.isEncrypted ? [effectivePassword ?? ""] : [],
                failOnExtraPrompt: true
            )
        }

        onEvent(.commandStarted(command.displayCommand))
        onEvent(.progress(0.15, "Verifying archive integrity…"))

        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }

        try ArchiveEngine.evaluatePTYResult(result)
        onEvent(.progress(1.0, "Verification passed"))

        let count = summary.fileCount > 0 ? summary.fileCount : summary.entries.count
        return TestIntegrityResult(
            passed: true,
            entriesChecked: count,
            message: "Verified \(count) \(count == 1 ? "item" : "items") with no errors detected."
        )
    }

    // MARK: - Private Creation Helpers

    private static func createAES256Archive(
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

        let display = ArchiveEngine.formatDisplayCommand(executable: bsdtarBinary, arguments: args)
        let command = PTYCommand(
            executablePath: bsdtarBinary,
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

        try ArchiveEngine.evaluatePTYResult(result)
    }

    private static func createStandardOrZipCryptoArchive(
        groups: [(parent: URL, items: [URL])],
        allInputs: [URL],
        outputURL: URL,
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        let fm = FileManager.default

        if groups.count > 1, let splitFlag = options.splitSize.zipFlagValue {
            let stageDir = fm.temporaryDirectory.appendingPathComponent("MacArchiverStage-\(UUID().uuidString)", isDirectory: true)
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

    private static func runSingleZipBatch(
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

        let display = ArchiveEngine.formatDisplayCommand(
            executable: zipBinary,
            arguments: args,
            workingDirectory: workingDirectory
        )
        let passwords = options.encryption == .zipCrypto ? [options.password, options.password] : []
        let command = PTYCommand(
            executablePath: zipBinary,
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

        try ArchiveEngine.evaluatePTYResult(result)
    }

    // MARK: - ZipInfo Parsers

    private static func detectAESStrengthIfNeeded(archiveURL: URL, entries: [ArchiveEntry]) async -> ArchiveEncryptionKind? {
        guard entries.contains(where: { $0.isEncrypted && $0.compressionMethod.lowercased() == "u099" }) else {
            return nil
        }

        guard let verbose = try? await PTYProcessRunner.runDirect(
            executablePath: zipInfoBinary,
            arguments: ["-v", archiveURL.path]
        ), verbose.exitCode == 0 else {
            return .aes256
        }

        let lines = verbose.stdout.components(separatedBy: .newlines)
        for (idx, line) in lines.enumerated() {
            if line.contains("0x9901") {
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

    private static func applyAESStrength(_ strength: ArchiveEncryptionKind?, to entries: [ArchiveEntry]) -> [ArchiveEntry] {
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

    private static func parseZipInfoList(_ output: String) -> [ArchiveEntry] {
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

    private static func parseZipInfoEntryLine(_ line: String, dateFormatter: DateFormatter) -> ArchiveEntry? {
        guard let firstChar = line.first,
              firstChar == "-" || firstChar == "d" || firstChar == "l" else {
            return nil
        }

        var tokens: [String] = []
        var idx = line.startIndex
        let end = line.endIndex

        while tokens.count < 8 && idx < end {
            while idx < end && line[idx].isWhitespace { idx = line.index(after: idx) }
            guard idx < end else { break }
            let tokenStart = idx
            while idx < end && !line[idx].isWhitespace { idx = line.index(after: idx) }
            tokens.append(String(line[tokenStart..<idx]))
        }

        guard tokens.count == 8, idx < end else { return nil }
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
        let modifiedDate = dateFormatter.date(from: tokens[7])
        let isDirectory = permissions.hasPrefix("d") || path.hasSuffix("/")
        let isEncrypted = flags.first?.isUppercase ?? false
        let kind: ArchiveEncryptionKind = isEncrypted ? (method.lowercased() == "u099" ? .aes256 : .zipCrypto) : .none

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
}
