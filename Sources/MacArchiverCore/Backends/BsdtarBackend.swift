import Foundation

enum BsdtarBackend {
    static let bsdtarBinary = "/usr/bin/bsdtar"
    static let gzipBinary = "/usr/bin/gzip"
    static let gunzipBinary = "/usr/bin/gunzip"
    static let bzip2Binary = "/usr/bin/bzip2"
    static let bunzip2Binary = "/usr/bin/bunzip2"

    // MARK: - Inspect

    static func inspect(archiveURL: URL, format: ArchiveFormat, archiveFileSize: Int64) async throws -> ArchiveSummary {
        if format == .gzip || format == .bzip2 {
            return try await inspectSingleStream(archiveURL: archiveURL, format: format, archiveFileSize: archiveFileSize)
        }

        let result = try await PTYProcessRunner.runDirect(
            executablePath: bsdtarBinary,
            arguments: ["-tvf", archiveURL.path]
        )

        guard result.exitCode == 0 else {
            let combined = (result.stderr + "\n" + result.stdout).trimmingCharacters(in: .whitespacesAndNewlines)
            if format == .rar && (combined.localizedCaseInsensitiveContains("encrypted") || combined.localizedCaseInsensitiveContains("passphrase") || combined.localizedCaseInsensitiveContains("unsupported")) {
                throw ArchiveError.missingTool(tool: .unar, reason: "This RAR archive uses RAR5 or encryption not supported by built-in bsdtar.")
            }
            throw ArchiveError.parseFailed(combined)
        }

        let entries = parseBsdtarList(result.stdout, method: format.shortBadge.lowercased())
        return ArchiveSummary(
            archiveURL: archiveURL,
            format: format,
            archiveFileSize: archiveFileSize,
            entries: entries
        )
    }

    private static func inspectSingleStream(
        archiveURL: URL,
        format: ArchiveFormat,
        archiveFileSize: Int64
    ) async throws -> ArchiveSummary {
        let baseName = archiveURL.deletingPathExtension().lastPathComponent
        let innerName = baseName.isEmpty ? "decompressed_file" : baseName
        var uncompressedSize = archiveFileSize

        if format == .gzip {
            if let res = try? await PTYProcessRunner.runDirect(executablePath: gzipBinary, arguments: ["-l", archiveURL.path]),
               res.exitCode == 0 {
                let lines = res.stdout.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                if let lastLine = lines.last {
                    let tokens = lastLine.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                    if tokens.count >= 2, let parsed = Int64(tokens[1]) {
                        uncompressedSize = parsed
                    }
                }
            }
        }

        let entry = ArchiveEntry(
            path: innerName,
            isDirectory: false,
            uncompressedSize: uncompressedSize,
            compressedSize: archiveFileSize,
            compressionMethod: format.shortBadge.lowercased(),
            modifiedDate: nil,
            permissions: "-rw-r--r--",
            isEncrypted: false,
            encryptionKind: .none
        )

        return ArchiveSummary(
            archiveURL: archiveURL,
            format: format,
            archiveFileSize: archiveFileSize,
            entries: [entry]
        )
    }

    // MARK: - Create

    static func create(
        inputs: [URL],
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        if options.format == .gzip || options.format == .bzip2 {
            try await createSingleStream(inputs: inputs, options: options, onEvent: onEvent)
            return
        }

        if options.encryption.requiresPassword {
            if options.format == .sevenZip {
                throw ArchiveError.missingTool(tool: .sevenZip, reason: "Built-in bsdtar only creates unencrypted .7z archives. Install 7-Zip (7zz) for AES-256 encrypted .7z.")
            }
            throw ArchiveError.unsupportedOperation("\(options.format.displayName) does not support native password encryption. Switch to ZIP, 7Z (with 7zz), or Apple Encrypted (.aea).")
        }

        let groups = ArchiveEngine.groupByParentDirectory(inputs)
        var args: [String] = ["-cvf", options.outputURL.path]

        switch options.format {
        case .tar:
            break
        case .tarGz:
            let lvl = max(1, options.level == .store ? 1 : options.level.rawValue)
            args.insert("-z", at: 0)
            args.append(contentsOf: ["--options", "gzip:compression-level=\(lvl)"])
        case .tarBz2:
            let lvl = max(1, options.level == .store ? 1 : options.level.rawValue)
            args.insert("-j", at: 0)
            args.append(contentsOf: ["--options", "bzip2:compression-level=\(lvl)"])
        case .tarXz:
            args.insert("-J", at: 0)
            args.append(contentsOf: ["--options", "xz:compression-level=\(options.level.rawValue),xz:threads=0"])
        case .tarZst:
            args.insert("--zstd", at: 0)
            args.append(contentsOf: ["--options", "zstd:compression-level=\(options.level.zstdLevel),zstd:threads=0"])
        case .sevenZip:
            let opt = options.level == .store
                ? "7zip:compression=store"
                : "7zip:compression=lzma2,7zip:compression-level=\(options.level.rawValue)"
            args.append(contentsOf: ["--format", "7zip", "--options", opt])
        default:
            throw ArchiveError.unsupportedOperation("Creating \(options.format.displayName) is not supported by bsdtar.")
        }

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
            displayCommand: display
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.1, "Creating \(options.format.shortBadge) archive…"))

        let counter = ProgressLineCounter(total: max(1, inputs.count))
        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
            if let fraction = counter.advanceAndEstimate(line: line) {
                onEvent(.progress(fraction, line))
            }
        }

        try ArchiveEngine.evaluatePTYResult(result)
    }

    private static func createSingleStream(
        inputs: [URL],
        options: CompressionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        guard inputs.count == 1 else {
            throw ArchiveError.unsupportedOperation("\(options.format.displayName) compresses a single file. Switch to TAR.GZ or TAR.BZ2 for multiple items.")
        }
        let inputURL = inputs[0]
        var isDir: ObjCBool = false
        FileManager.default.fileExists(atPath: inputURL.path, isDirectory: &isDir)
        guard !isDir.boolValue else {
            throw ArchiveError.unsupportedOperation("\(options.format.displayName) cannot compress folders directly. Switch to TAR.GZ or TAR.BZ2.")
        }

        let binary = options.format == .gzip ? gzipBinary : bzip2Binary
        let levelFlag = "-\(max(1, options.level == .store ? 1 : options.level.rawValue))"
        let args = [levelFlag, "-c", inputURL.path]
        let display = ArchiveEngine.formatDisplayCommand(executable: binary, arguments: args) + " > '\(options.outputURL.path)'"

        onEvent(.commandStarted(display))
        onEvent(.progress(0.15, "Compressing \(inputURL.lastPathComponent)…"))

        try await runStreamToFile(executable: binary, arguments: args, outputFileURL: options.outputURL)
    }

    // MARK: - Extract

    static func extract(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> URL {
        if summary.format == .gzip || summary.format == .bzip2 {
            return try await extractSingleStream(archiveURL: archiveURL, summary: summary, options: options, onEvent: onEvent)
        }

        let (targetDir, usedEnclosingFolder) = try ArchiveEngine.resolveExtractionTarget(
            archiveURL: archiveURL,
            summary: summary,
            options: options
        )

        let selected = (options.selectedEntryPaths ?? []).filter { !$0.isEmpty }
        let counter = ProgressLineCounter(total: max(1, selected.isEmpty ? summary.entries.count : selected.count))

        var args = ["-xvf", archiveURL.path, "-C", targetDir.path]
        if options.overwritePolicy == .skip {
            args.append("-k")
        }
        if !selected.isEmpty {
            args.append("--")
            args.append(contentsOf: selected.map { ArchiveEngine.escapeGlobPattern($0) })
        }

        let display = ArchiveEngine.formatDisplayCommand(executable: bsdtarBinary, arguments: args)
        let command = PTYCommand(
            executablePath: bsdtarBinary,
            arguments: args,
            displayCommand: display
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.1, "Extracting \(summary.format.shortBadge)…"))

        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
            if let fraction = counter.advanceAndEstimate(line: line) {
                onEvent(.progress(fraction, line))
            }
        }

        if result.exitCode != 0 && summary.format == .rar {
            throw ArchiveError.missingTool(tool: .unar, reason: "Built-in bsdtar could not extract this RAR archive. Install unar for full RAR5 & encrypted RAR support.")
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

    private static func extractSingleStream(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: options.destinationDirectory, withIntermediateDirectories: true)

        let innerName = summary.entries.first?.name ?? (archiveURL.deletingPathExtension().lastPathComponent.isEmpty ? "extracted" : archiveURL.deletingPathExtension().lastPathComponent)
        let outputURL = options.destinationDirectory.appendingPathComponent(innerName)

        if fm.fileExists(atPath: outputURL.path) {
            if options.overwritePolicy == .skip {
                onEvent(.outputLine("Skipping existing file: \(outputURL.lastPathComponent)"))
                onEvent(.progress(1.0, "Skipped existing file"))
                return outputURL
            } else {
                try fm.removeItem(at: outputURL)
            }
        }

        let binary = summary.format == .gzip ? gunzipBinary : bunzip2Binary
        let args = ["-c", archiveURL.path]
        let display = ArchiveEngine.formatDisplayCommand(executable: binary, arguments: args) + " > '\(outputURL.path)'"
        onEvent(.commandStarted(display))
        onEvent(.progress(0.2, "Decompressing \(archiveURL.lastPathComponent)…"))

        try await runStreamToFile(executable: binary, arguments: args, outputFileURL: outputURL)
        onEvent(.progress(1.0, "Extraction complete"))
        return outputURL
    }

    // MARK: - Test

    static func test(
        archiveURL: URL,
        summary: ArchiveSummary,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> TestIntegrityResult {
        if summary.format == .gzip || summary.format == .bzip2 {
            let binary = summary.format == .gzip ? gzipBinary : bzip2Binary
            let args = ["-t", archiveURL.path]
            let display = ArchiveEngine.formatDisplayCommand(executable: binary, arguments: args)
            onEvent(.commandStarted(display))
            let res = try await PTYProcessRunner.runDirect(executablePath: binary, arguments: args)
            if !res.stderr.isEmpty { onEvent(.outputLine(res.stderr)) }
            guard res.exitCode == 0 else {
                throw ArchiveError.processFailed(exitCode: res.exitCode, message: res.stderr)
            }
            return TestIntegrityResult(passed: true, entriesChecked: 1, message: "Verified compressed stream with no errors.")
        }

        let args = ["-xOf", archiveURL.path]
        let display = ArchiveEngine.formatDisplayCommand(executable: bsdtarBinary, arguments: args) + " >/dev/null"
        let command = PTYCommand(
            executablePath: bsdtarBinary,
            arguments: args,
            displayCommand: display,
            redirectStdoutToDevNull: true
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.2, "Verifying \(summary.format.shortBadge) archive…"))

        let result = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }

        try ArchiveEngine.evaluatePTYResult(result)
        let count = summary.fileCount > 0 ? summary.fileCount : summary.entries.count
        return TestIntegrityResult(
            passed: true,
            entriesChecked: count,
            message: "Verified \(count) \(count == 1 ? "item" : "items") with no errors detected."
        )
    }

    // MARK: - Helpers

    private static func runStreamToFile(executable: String, arguments: [String], outputFileURL: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let fm = FileManager.default
                fm.createFile(atPath: outputFileURL.path, contents: nil)
                guard let outHandle = try? FileHandle(forWritingTo: outputFileURL) else {
                    continuation.resume(throwing: ArchiveError.invalidDestination("Cannot write to \(outputFileURL.path)"))
                    return
                }
                defer { try? outHandle.close() }

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: executable)
                proc.arguments = arguments
                proc.standardOutput = outHandle
                let errPipe = Pipe()
                proc.standardError = errPipe
                proc.standardInput = FileHandle.nullDevice

                do {
                    try proc.run()
                } catch {
                    try? fm.removeItem(at: outputFileURL)
                    continuation.resume(throwing: error)
                    return
                }

                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                proc.waitUntilExit()

                if proc.terminationStatus != 0 {
                    try? fm.removeItem(at: outputFileURL)
                    let msg = String(data: errData, encoding: .utf8) ?? ""
                    continuation.resume(throwing: ArchiveError.processFailed(exitCode: proc.terminationStatus, message: msg))
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    static func parseBsdtarList(_ output: String, method: String = "archive") -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            guard let first = line.first, first == "-" || first == "d" || first == "l" else {
                continue
            }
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

            var path = String(line[idx..<end])
            // Handle symlink display "link -> target" in tar -tv
            if first == "l", let arrowRange = path.range(of: " -> ") {
                path = String(path[..<arrowRange.lowerBound])
            }
            let perms = tokens[0]
            let size = Int64(tokens[4]) ?? 0
            let isDir = perms.hasPrefix("d") || path.hasSuffix("/")

            entries.append(ArchiveEntry(
                path: path,
                isDirectory: isDir,
                uncompressedSize: size,
                compressedSize: size,
                compressionMethod: method,
                modifiedDate: nil,
                permissions: perms,
                isEncrypted: false,
                encryptionKind: .none
            ))
        }
        return entries
    }
}
