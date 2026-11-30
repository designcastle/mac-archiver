import Foundation

enum AppleArchiveBackend {
    static let aaBinary = "/usr/bin/aa"
    static let aeaBinary = "/usr/bin/aea"

    // MARK: - Inspect

    static func inspect(
        archiveURL: URL,
        format: ArchiveFormat,
        archiveFileSize: Int64,
        password: String? = nil,
        keyfileURL: URL? = nil
    ) async throws -> ArchiveSummary {
        if format == .appleEncryptedArchive {
            guard !(password ?? "").isEmpty || keyfileURL != nil else {
                return ArchiveSummary(
                    archiveURL: archiveURL,
                    format: .appleEncryptedArchive,
                    archiveFileSize: archiveFileSize,
                    entries: [],
                    overrideEncryptionKind: .appleScrypt,
                    isHeaderEncrypted: true
                )
            }

            let effective = try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
            let tempAAR = FileManager.default.temporaryDirectory
                .appendingPathComponent("MacArchiver-aea-\(UUID().uuidString).aar")
            defer { try? FileManager.default.removeItem(at: tempAAR) }

            try await decryptAEA(inputURL: archiveURL, outputAARURL: tempAAR, secret: effective)
            let entries = try await listAAREntries(aarURL: tempAAR, encrypted: true)
            return ArchiveSummary(
                archiveURL: archiveURL,
                format: .appleEncryptedArchive,
                archiveFileSize: archiveFileSize,
                entries: entries,
                overrideEncryptionKind: .appleScrypt,
                isHeaderEncrypted: false
            )
        }

        let entries = try await listAAREntries(aarURL: archiveURL, encrypted: false)
        return ArchiveSummary(
            archiveURL: archiveURL,
            format: .appleArchive,
            archiveFileSize: archiveFileSize,
            entries: entries
        )
    }

    private static func listAAREntries(aarURL: URL, encrypted: Bool) async throws -> [ArchiveEntry] {
        let res = try await PTYProcessRunner.runDirect(
            executablePath: aaBinary,
            arguments: ["list", "-v", "-i", aarURL.path]
        )
        guard res.exitCode == 0 else {
            throw ArchiveError.parseFailed(res.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        var entries: [ArchiveEntry] = []
        for rawLine in res.stdout.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = line.first, first == "F" || first == "D" || first == "L" else {
                continue
            }
            guard let patRange = line.range(of: "PAT=") else { continue }
            let afterPat = line[patRange.upperBound...]
            let path: String
            if let uidRange = afterPat.range(of: " UID=") {
                path = String(afterPat[..<uidRange.lowerBound])
            } else if let spaceIdx = afterPat.firstIndex(of: " ") {
                path = String(afterPat[..<spaceIdx])
            } else {
                path = String(afterPat)
            }
            guard !path.isEmpty else { continue }

            var size: Int64 = 0
            if let datStart = line.range(of: "DAT["),
               let datEnd = line[datStart.upperBound...].firstIndex(of: "]"),
               let parsed = Int64(line[datStart.upperBound..<datEnd]) {
                size = parsed
            }

            let isDir = (first == "D")
            let normalizedPath = isDir && !path.hasSuffix("/") ? "\(path)/" : path
            entries.append(ArchiveEntry(
                path: normalizedPath,
                isDirectory: isDir,
                uncompressedSize: size,
                compressedSize: size,
                compressionMethod: encrypted ? "aea" : "aa",
                modifiedDate: nil,
                permissions: isDir ? "drwxr-xr-x" : "-rw-r--r--",
                isEncrypted: encrypted,
                encryptionKind: encrypted ? .appleScrypt : .none
            ))
        }
        return entries
    }

    // MARK: - Create

    static func create(
        inputs: [URL],
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        let fm = FileManager.default
        let isEncrypted = (options.format == .appleEncryptedArchive) || options.encryption.requiresPassword
        if isEncrypted && options.password.isEmpty && options.keyfileURL == nil {
            throw ArchiveError.passwordRequired
        }

        let algo = options.level.appleArchiveAlgorithm
        let groups = ArchiveEngine.groupByParentDirectory(inputs)

        let aarTargetURL: URL
        let tempAAR: URL?
        if isEncrypted {
            let tmp = fm.temporaryDirectory.appendingPathComponent("MacArchiver-\(UUID().uuidString).aar")
            aarTargetURL = tmp
            tempAAR = tmp
        } else {
            aarTargetURL = options.outputURL
            tempAAR = nil
        }
        defer {
            if let tempAAR { try? fm.removeItem(at: tempAAR) }
        }

        if groups.count == 1 {
            let parent = groups[0].parent
            var args = ["archive", "-a", algo, "-d", parent.path]
            for item in groups[0].items {
                args.append(contentsOf: ["-include-path", item.lastPathComponent])
            }
            args.append(contentsOf: ["-o", aarTargetURL.path])

            let display = ArchiveEngine.formatDisplayCommand(executable: aaBinary, arguments: args)
            onEvent(.commandStarted(display))
            onEvent(.progress(0.2, "Archiving with Apple Archive (\(algo))…"))

            let res = try await PTYProcessRunner.runDirect(executablePath: aaBinary, arguments: args)
            if !res.stderr.isEmpty { onEvent(.outputLine(res.stderr)) }
            guard res.exitCode == 0 else {
                throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
            }
        } else {
            let stageDir = fm.temporaryDirectory.appendingPathComponent("MacArchiverAAStage-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: stageDir) }

            for item in inputs {
                let dest = stageDir.appendingPathComponent(item.lastPathComponent)
                if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
                do {
                    try fm.linkItem(at: item, to: dest)
                } catch {
                    try fm.copyItem(at: item, to: dest)
                }
            }

            let args = ["archive", "-a", algo, "-d", stageDir.path, "-o", aarTargetURL.path]
            let display = ArchiveEngine.formatDisplayCommand(executable: aaBinary, arguments: args)
            onEvent(.commandStarted(display))
            onEvent(.progress(0.2, "Archiving with Apple Archive (\(algo))…"))

            let res = try await PTYProcessRunner.runDirect(executablePath: aaBinary, arguments: args)
            if !res.stderr.isEmpty { onEvent(.outputLine(res.stderr)) }
            guard res.exitCode == 0 else {
                throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
            }
        }

        if isEncrypted {
            let effective = try ArchiveEngine.deriveEffectivePassword(password: options.password, keyfileURL: options.keyfileURL)
            try await encryptAEA(
                inputAARURL: aarTargetURL,
                outputAEAURL: options.outputURL,
                algo: algo,
                secret: effective,
                onEvent: onEvent
            )
        }
    }

    // MARK: - Extract

    static func extract(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        let isEncrypted = summary.format == .appleEncryptedArchive || summary.encryptionKind.isEncrypted

        let resolvedSummary: ArchiveSummary
        let aarToExtract: URL
        var tempAAR: URL? = nil
        defer {
            if let tempAAR { try? fm.removeItem(at: tempAAR) }
        }

        if isEncrypted {
            guard !(options.password ?? "").isEmpty || options.keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            let effective = try ArchiveEngine.deriveEffectivePassword(password: options.password ?? "", keyfileURL: options.keyfileURL)
            let tmp = fm.temporaryDirectory.appendingPathComponent("MacArchiver-dec-\(UUID().uuidString).aar")
            tempAAR = tmp
            onEvent(.progress(0.15, "Decrypting Apple Encrypted Archive…"))
            try await decryptAEA(inputURL: archiveURL, outputAARURL: tmp, secret: effective, onEvent: onEvent)
            aarToExtract = tmp
            if summary.entries.isEmpty {
                let entries = try await listAAREntries(aarURL: tmp, encrypted: true)
                resolvedSummary = ArchiveSummary(
                    archiveURL: archiveURL,
                    format: .appleEncryptedArchive,
                    archiveFileSize: summary.archiveFileSize,
                    entries: entries,
                    overrideEncryptionKind: .appleScrypt
                )
            } else {
                resolvedSummary = summary
            }
        } else {
            resolvedSummary = summary
            aarToExtract = archiveURL
        }

        let (targetDir, usedEnclosingFolder) = try ArchiveEngine.resolveExtractionTarget(
            archiveURL: archiveURL,
            summary: resolvedSummary,
            options: options
        )

        let selected = (options.selectedEntryPaths ?? []).filter { !$0.isEmpty }
        var args = ["extract", "-i", aarToExtract.path, "-d", targetDir.path]
        for path in selected {
            let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
            args.append(contentsOf: ["-include-path", trimmed])
        }

        let display = ArchiveEngine.formatDisplayCommand(executable: aaBinary, arguments: args)
        onEvent(.commandStarted(display))
        onEvent(.progress(0.55, "Extracting Apple Archive…"))

        let res = try await PTYProcessRunner.runDirect(executablePath: aaBinary, arguments: args)
        if !res.stderr.isEmpty { onEvent(.outputLine(res.stderr)) }
        guard res.exitCode == 0 else {
            throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
        }

        onEvent(.progress(1.0, "Extraction complete"))
        return ArchiveEngine.resolveRevealURL(
            targetDir: targetDir,
            summary: resolvedSummary,
            usedEnclosingFolder: usedEnclosingFolder,
            selected: selected
        )
    }

    // MARK: - Test

    static func test(
        archiveURL: URL,
        summary: ArchiveSummary,
        password: String?,
        keyfileURL: URL?,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> TestIntegrityResult {
        if summary.format == .appleEncryptedArchive || summary.encryptionKind.isEncrypted {
            guard !(password ?? "").isEmpty || keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            let effective = try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("MacArchiver-test-\(UUID().uuidString).aar")
            defer { try? FileManager.default.removeItem(at: tmp) }
            try await decryptAEA(inputURL: archiveURL, outputAARURL: tmp, secret: effective, onEvent: onEvent)
            let entries = try await listAAREntries(aarURL: tmp, encrypted: true)
            return TestIntegrityResult(passed: true, entriesChecked: entries.count, message: "Verified AEAD authentication tag and \(entries.count) entries.")
        }

        let args = ["list", "-i", archiveURL.path]
        let display = ArchiveEngine.formatDisplayCommand(executable: aaBinary, arguments: args)
        onEvent(.commandStarted(display))
        let res = try await PTYProcessRunner.runDirect(executablePath: aaBinary, arguments: args)
        guard res.exitCode == 0 else {
            throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
        }
        let count = summary.fileCount > 0 ? summary.fileCount : summary.entries.count
        return TestIntegrityResult(passed: true, entriesChecked: count, message: "Verified \(count) Apple Archive entries.")
    }

    // MARK: - Ephemeral 0600 Password File for AEA

    private static func encryptAEA(
        inputAARURL: URL,
        outputAEAURL: URL,
        algo: String,
        secret: String,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        try await withEphemeralPasswordFile(secret) { pwFile in
            let args = [
                "encrypt",
                "-profile", "5",
                "-a", algo,
                "-i", inputAARURL.path,
                "-o", outputAEAURL.path,
                "-password", pwFile.path
            ]
            let display = ArchiveEngine.formatDisplayCommand(executable: aeaBinary, arguments: [
                "encrypt", "-profile", "5", "-a", algo, "-i", inputAARURL.path, "-o", outputAEAURL.path, "-password", "••••"
            ])
            onEvent(.commandStarted(display))
            onEvent(.progress(0.6, "Encrypting with Apple Scrypt + AES-CTR…"))

            let res = try await PTYProcessRunner.runDirect(executablePath: aeaBinary, arguments: args)
            if !res.stderr.isEmpty { onEvent(.outputLine(res.stderr)) }
            guard res.exitCode == 0 else {
                if res.stderr.localizedCaseInsensitiveContains("password is too short") {
                    throw ArchiveError.unsupportedOperation("Apple Encrypted Archive (.aea) requires a password of at least 20 characters (or attach a Keyfile).")
                }
                throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
            }
        }
    }

    private static func decryptAEA(
        inputURL: URL,
        outputAARURL: URL,
        secret: String,
        onEvent: (@Sendable (ArchiveProgressEvent) -> Void)? = nil
    ) async throws {
        try await withEphemeralPasswordFile(secret) { pwFile in
            let args = [
                "decrypt",
                "-i", inputURL.path,
                "-o", outputAARURL.path,
                "-password", pwFile.path
            ]
            let display = ArchiveEngine.formatDisplayCommand(executable: aeaBinary, arguments: [
                "decrypt", "-i", inputURL.path, "-o", outputAARURL.path, "-password", "••••"
            ])
            onEvent?(.commandStarted(display))

            let res = try await PTYProcessRunner.runDirect(executablePath: aeaBinary, arguments: args)
            if !res.stderr.isEmpty { onEvent?(.outputLine(res.stderr)) }
            guard res.exitCode == 0 else {
                let lower = (res.stderr + " " + res.stdout).lowercased()
                if lower.contains("password") || lower.contains("key") || lower.contains("auth") || lower.contains("decrypt") || lower.contains("error") {
                    throw ArchiveError.incorrectPassword
                }
                throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
            }
        }
    }

    private static func withEphemeralPasswordFile<T>(
        _ secret: String,
        body: (URL) async throws -> T
    ) async throws -> T {
        let fm = FileManager.default
        let pwFile = fm.temporaryDirectory.appendingPathComponent("macarchiver-pw-\(UUID().uuidString)")
        let data = Data(secret.utf8)
        fm.createFile(atPath: pwFile.path, contents: data, attributes: [.posixPermissions: NSNumber(value: Int16(0o600))])
        defer {
            if let handle = try? FileHandle(forWritingTo: pwFile) {
                let zeros = Data(repeating: 0, count: max(64, data.count))
                try? handle.seek(toOffset: 0)
                try? handle.write(contentsOf: zeros)
                try? handle.close()
            }
            try? fm.removeItem(at: pwFile)
        }
        return try await body(pwFile)
    }
}
