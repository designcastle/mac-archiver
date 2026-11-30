import Foundation

enum SevenZipBackend {
    static func inspect(
        archiveURL: URL,
        archiveFileSize: Int64,
        tools: ToolRegistrySnapshot,
        password: String? = nil,
        keyfileURL: URL? = nil
    ) async throws -> ArchiveSummary {
        guard let exe = tools.executable(for: .sevenZip) else {
            return try await BsdtarBackend.inspect(archiveURL: archiveURL, format: .sevenZip, archiveFileSize: archiveFileSize)
        }

        let hasSecret = !(password ?? "").isEmpty || keyfileURL != nil
        let effective = hasSecret
            ? try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
            : nil

        var args = ["l", "-slt", archiveURL.path]
        if effective == nil {
            // Ensure 7zz does not block waiting for header password when inspecting unprompted
            args.insert("-p", at: 1)
        }

        let cmd = PTYCommand(
            executablePath: exe.path,
            arguments: effective == nil ? ["l", "-slt", "-p", archiveURL.path] : ["l", "-slt", archiveURL.path],
            displayCommand: ArchiveEngine.formatDisplayCommand(executable: exe.path, arguments: ["l", "-slt", archiveURL.path]),
            passwords: effective.map { [$0] } ?? [],
            failOnExtraPrompt: true
        )

        let res = try await PTYProcessRunner.run(cmd)
        if res.detectedWrongPassword || res.output.lowercased().contains("wrong password") || res.output.lowercased().contains("can not open encrypted archive") {
            if hasSecret {
                throw ArchiveError.incorrectPassword
            }
            return ArchiveSummary(
                archiveURL: archiveURL,
                format: .sevenZip,
                archiveFileSize: archiveFileSize,
                entries: [],
                overrideEncryptionKind: .aes256SevenZip,
                isHeaderEncrypted: true
            )
        }

        guard res.exitCode == 0 else {
            throw ArchiveError.parseFailed(res.output)
        }

        let entries = parse7zSltOutput(res.output)
        return ArchiveSummary(
            archiveURL: archiveURL,
            format: .sevenZip,
            archiveFileSize: archiveFileSize,
            entries: entries
        )
    }

    static func create(
        inputs: [URL],
        options: CompressionOptions,
        tools: ToolRegistrySnapshot,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        guard let exe = tools.executable(for: .sevenZip) else {
            if options.encryption.requiresPassword || options.splitSize != .off || options.encryptFileNames {
                throw ArchiveError.missingTool(tool: .sevenZip, reason: "AES-256 encryption, filename encryption, and split .7z archives require 7-Zip (7zz).")
            }
            try await BsdtarBackend.create(inputs: inputs, options: options, onEvent: onEvent)
            return
        }

        let isEncrypted = options.encryption.requiresPassword
        let effectivePassword: String?
        if isEncrypted {
            guard !options.password.isEmpty || options.keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            effectivePassword = try ArchiveEngine.deriveEffectivePassword(password: options.password, keyfileURL: options.keyfileURL)
        } else {
            effectivePassword = nil
        }

        let mx: String
        switch options.level {
        case .store: mx = "-mx=0"
        case .fast: mx = "-mx=1"
        case .balanced: mx = "-mx=5"
        case .best: mx = "-mx=9"
        }

        var args = ["a", "-t7z", "-m0=lzma2", mx, "-y"]
        if effectivePassword != nil {
            args.append("-p")
            if options.encryptFileNames {
                args.append("-mhe=on")
            }
        }
        if let splitFlag = options.splitSize.zipFlagValue {
            args.append("-v\(splitFlag)")
        }
        if options.excludeMacMetadata {
            args.append(contentsOf: ["-xr!.DS_Store", "-xr!__MACOSX", "-xr!._*"])
        }
        if !options.preserveSymlinks {
            args.append("-l")
        }

        args.append(options.outputURL.path)
        let groups = ArchiveEngine.groupByParentDirectory(inputs)
        let workingDir: URL?
        if groups.count == 1 {
            workingDir = groups[0].parent
            args.append(contentsOf: groups[0].items.map(\.lastPathComponent))
        } else {
            workingDir = nil
            args.append(contentsOf: inputs.map(\.path))
        }

        let display = ArchiveEngine.formatDisplayCommand(executable: exe.path, arguments: args, workingDirectory: workingDir)
        let passwords = effectivePassword.map { [$0, $0] } ?? []
        let command = PTYCommand(
            executablePath: exe.path,
            arguments: args,
            workingDirectory: workingDir,
            displayCommand: display,
            passwords: passwords,
            failOnExtraPrompt: false
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.1, "Creating 7-Zip archive…"))

        let res = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }
        try ArchiveEngine.evaluatePTYResult(res)
    }

    static func extract(
        archiveURL: URL,
        summary: ArchiveSummary,
        options: ExtractionOptions,
        tools: ToolRegistrySnapshot,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> URL {
        guard let exe = tools.executable(for: .sevenZip) else {
            if summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted {
                throw ArchiveError.missingTool(tool: .sevenZip, reason: "Encrypted .7z archives require 7-Zip (7zz).")
            }
            return try await BsdtarBackend.extract(archiveURL: archiveURL, summary: summary, options: options, onEvent: onEvent)
        }

        let needsPassword = summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted
        let effective: String?
        if needsPassword {
            guard !(options.password ?? "").isEmpty || options.keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            effective = try ArchiveEngine.deriveEffectivePassword(password: options.password ?? "", keyfileURL: options.keyfileURL)
        } else {
            effective = nil
        }

        let (targetDir, usedEnclosingFolder) = try ArchiveEngine.resolveExtractionTarget(
            archiveURL: archiveURL,
            summary: summary,
            options: options
        )

        let selected = (options.selectedEntryPaths ?? []).filter { !$0.isEmpty }
        let overwriteFlag = options.overwritePolicy == .overwrite ? "-aoa" : "-aos"
        var args = ["x", archiveURL.path, "-o\(targetDir.path)", overwriteFlag, "-y"]
        if !selected.isEmpty {
            args.append(contentsOf: selected)
        }

        let display = ArchiveEngine.formatDisplayCommand(executable: exe.path, arguments: args)
        let command = PTYCommand(
            executablePath: exe.path,
            arguments: args,
            displayCommand: display,
            passwords: effective.map { [$0] } ?? [],
            failOnExtraPrompt: true
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.15, "Extracting 7-Zip archive…"))

        let res = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }
        try ArchiveEngine.evaluatePTYResult(res)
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
        tools: ToolRegistrySnapshot,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws -> TestIntegrityResult {
        guard let exe = tools.executable(for: .sevenZip) else {
            if summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted {
                throw ArchiveError.missingTool(tool: .sevenZip, reason: "Testing encrypted .7z archives requires 7-Zip (7zz).")
            }
            return try await BsdtarBackend.test(archiveURL: archiveURL, summary: summary, onEvent: onEvent)
        }

        let needsPassword = summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted
        let effective: String?
        if needsPassword {
            guard !(password ?? "").isEmpty || keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            effective = try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
        } else {
            effective = nil
        }

        let args = ["t", archiveURL.path, "-y"]
        let display = ArchiveEngine.formatDisplayCommand(executable: exe.path, arguments: args)
        let command = PTYCommand(
            executablePath: exe.path,
            arguments: args,
            displayCommand: display,
            passwords: effective.map { [$0] } ?? [],
            failOnExtraPrompt: true
        )

        onEvent(.commandStarted(display))
        let res = try await PTYProcessRunner.run(command) { line in
            onEvent(.outputLine(line))
        }
        try ArchiveEngine.evaluatePTYResult(res)
        let count = summary.fileCount > 0 ? summary.fileCount : summary.entries.count
        return TestIntegrityResult(passed: true, entriesChecked: count, message: "Verified \(count) 7-Zip entries.")
    }

    private static func parse7zSltOutput(_ output: String) -> [ArchiveEntry] {
        var entries: [ArchiveEntry] = []
        var path: String?
        var size: Int64 = 0
        var packedSize: Int64 = 0
        var isDir = false
        var encrypted = false
        var method = "lzma2"

        func flush() {
            guard let p = path, !p.isEmpty else { return }
            let normalized = isDir && !p.hasSuffix("/") ? "\(p)/" : p
            entries.append(ArchiveEntry(
                path: normalized,
                isDirectory: isDir,
                uncompressedSize: size,
                compressedSize: packedSize,
                compressionMethod: method,
                modifiedDate: nil,
                permissions: isDir ? "drwxr-xr-x" : "-rw-r--r--",
                isEncrypted: encrypted,
                encryptionKind: encrypted ? .aes256SevenZip : .none
            ))
            path = nil
            size = 0
            packedSize = 0
            isDir = false
            encrypted = false
            method = "lzma2"
        }

        var inEntriesSection = false
        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))
            if line == "----------" {
                inEntriesSection = true
                continue
            }
            guard inEntriesSection else { continue }
            if line.isEmpty {
                flush()
                continue
            }
            if let eq = line.range(of: " = ") {
                let key = String(line[..<eq.lowerBound])
                let val = String(line[eq.upperBound...])
                switch key {
                case "Path": path = val
                case "Size": size = Int64(val) ?? 0
                case "Packed Size": packedSize = Int64(val) ?? 0
                case "Folder": isDir = (val == "+")
                case "Attributes":
                    if val.hasPrefix("D") { isDir = true }
                case "Encrypted": encrypted = (val == "+")
                case "Method": method = val
                default: break
                }
            }
        }
        flush()
        return entries
    }
}
