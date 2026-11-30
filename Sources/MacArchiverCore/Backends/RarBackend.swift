import Foundation

enum RarBackend {
    static func inspect(
        archiveURL: URL,
        archiveFileSize: Int64,
        tools: ToolRegistrySnapshot,
        password: String? = nil,
        keyfileURL: URL? = nil
    ) async throws -> ArchiveSummary {
        // 1. Prefer lsar (from unar package) with JSON output
        if let lsar = tools.status(for: .unar).companionURL {
            var args = ["-j"]
            let hasSecret = !(password ?? "").isEmpty || keyfileURL != nil
            if hasSecret {
                let effective = try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
                args.append(contentsOf: ["-password", effective])
            }
            args.append(archiveURL.path)

            let res = try await PTYProcessRunner.runDirect(executablePath: lsar.path, arguments: args)
            if res.exitCode == 0, let data = res.stdout.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rawEntries = json["lsarContents"] as? [[String: Any]] {
                let entries = rawEntries.compactMap { item -> ArchiveEntry? in
                    guard let name = item["XADFileName"] as? String else { return nil }
                    let isDir = (item["XADIsDirectory"] as? Bool) ?? false
                    let size = (item["XADFileSize"] as? NSNumber)?.int64Value ?? 0
                    let cmp = (item["XADCompressedSize"] as? NSNumber)?.int64Value ?? size
                    let enc = (item["XADIsEncrypted"] as? Bool) ?? false
                    let path = isDir && !name.hasSuffix("/") ? "\(name)/" : name
                    return ArchiveEntry(
                        path: path,
                        isDirectory: isDir,
                        uncompressedSize: size,
                        compressedSize: cmp,
                        compressionMethod: "rar",
                        modifiedDate: nil,
                        permissions: isDir ? "drwxr-xr-x" : "-rw-r--r--",
                        isEncrypted: enc,
                        encryptionKind: enc ? .rarEncrypted : .none
                    )
                }
                let headerEnc = (json["lsarProperties"] as? [String: Any])?["XADIsEncrypted"] as? Bool ?? false
                return ArchiveSummary(
                    archiveURL: archiveURL,
                    format: .rar,
                    archiveFileSize: archiveFileSize,
                    entries: entries,
                    overrideEncryptionKind: headerEnc ? .rarEncrypted : nil,
                    isHeaderEncrypted: headerEnc && entries.isEmpty
                )
            }
        }

        // 2. Fallback to built-in bsdtar (works for unencrypted RAR3/basic)
        return try await BsdtarBackend.inspect(archiveURL: archiveURL, format: .rar, archiveFileSize: archiveFileSize)
    }

    static func create(
        inputs: [URL],
        options: CompressionOptions,
        tools: ToolRegistrySnapshot,
        onEvent: @escaping @Sendable (ArchiveProgressEvent) -> Void
    ) async throws {
        guard tools.canCreateRar, let rarExe = tools.status(for: .rar).executableURL else {
            throw ArchiveError.missingTool(tool: .rar, reason: "Creating .rar archives requires RARLAB's rar CLI.")
        }

        let effective: String?
        if options.encryption.requiresPassword {
            guard !options.password.isEmpty || options.keyfileURL != nil else {
                throw ArchiveError.passwordRequired
            }
            effective = try ArchiveEngine.deriveEffectivePassword(password: options.password, keyfileURL: options.keyfileURL)
        } else {
            effective = nil
        }

        let levelNum: String
        switch options.level {
        case .store: levelNum = "-m0"
        case .fast: levelNum = "-m1"
        case .balanced: levelNum = "-m3"
        case .best: levelNum = "-m5"
        }

        var args = ["a", levelNum, "-y"]
        if effective != nil {
            args.append(options.encryptFileNames ? "-hp" : "-p")
        }
        if options.excludeMacMetadata {
            args.append(contentsOf: ["-x*.DS_Store", "-x*/.DS_Store", "-x*__MACOSX*", "-x*._*"])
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

        let display = ArchiveEngine.formatDisplayCommand(executable: rarExe.path, arguments: args, workingDirectory: workingDir)
        let command = PTYCommand(
            executablePath: rarExe.path,
            arguments: args,
            workingDirectory: workingDir,
            displayCommand: display,
            passwords: effective.map { [$0, $0] } ?? [],
            failOnExtraPrompt: false
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.15, "Creating RAR archive…"))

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
        guard let extractor = tools.bestRarExtractor else {
            if summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted {
                throw ArchiveError.missingTool(tool: .unar, reason: "Encrypted RAR archives require unar or unrar.")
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
        let args: [String]
        let passwords: [String]

        if extractor.kind == .unar {
            var list = ["-o", targetDir.path, "-D"]
            list.append(options.overwritePolicy == .overwrite ? "-f" : "-s")
            list.append(archiveURL.path)
            if !selected.isEmpty { list.append(contentsOf: selected) }
            args = list
            passwords = effective.map { [$0] } ?? []
        } else {
            var list = ["x", options.overwritePolicy == .overwrite ? "-o+" : "-o-", "-y", archiveURL.path]
            if !selected.isEmpty { list.append(contentsOf: selected) }
            list.append(targetDir.path + "/")
            args = list
            passwords = effective.map { [$0] } ?? []
        }

        let display = ArchiveEngine.formatDisplayCommand(executable: extractor.executable.path, arguments: args)
        let command = PTYCommand(
            executablePath: extractor.executable.path,
            arguments: args,
            displayCommand: display,
            passwords: passwords,
            failOnExtraPrompt: true
        )

        onEvent(.commandStarted(display))
        onEvent(.progress(0.15, "Extracting RAR archive…"))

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
        guard let extractor = tools.bestRarExtractor else {
            if summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted {
                throw ArchiveError.missingTool(tool: .unar, reason: "Testing encrypted RAR archives requires unar or unrar.")
            }
            return try await BsdtarBackend.test(archiveURL: archiveURL, summary: summary, onEvent: onEvent)
        }

        if extractor.kind == .rar {
            let needsPassword = summary.encryptionKind.isEncrypted || summary.isHeaderEncrypted
            let effective = needsPassword
                ? try ArchiveEngine.deriveEffectivePassword(password: password ?? "", keyfileURL: keyfileURL)
                : nil
            let args = ["t", "-y", archiveURL.path]
            let display = ArchiveEngine.formatDisplayCommand(executable: extractor.executable.path, arguments: args)
            let cmd = PTYCommand(
                executablePath: extractor.executable.path,
                arguments: args,
                displayCommand: display,
                passwords: effective.map { [$0] } ?? [],
                failOnExtraPrompt: true
            )
            onEvent(.commandStarted(display))
            let res = try await PTYProcessRunner.run(cmd) { line in onEvent(.outputLine(line)) }
            try ArchiveEngine.evaluatePTYResult(res)
            return TestIntegrityResult(passed: true, entriesChecked: summary.fileCount, message: "Verified RAR archive.")
        }

        // unar test via extracting to temp dir
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("MacArchiver-rartest-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tmp) }
        let testOpts = ExtractionOptions(destinationDirectory: tmp, overwritePolicy: .overwrite, smartEnclosingFolder: false, password: password, keyfileURL: keyfileURL)
        _ = try await extract(archiveURL: archiveURL, summary: summary, options: testOpts, tools: tools, onEvent: onEvent)
        return TestIntegrityResult(passed: true, entriesChecked: summary.fileCount, message: "Verified RAR archive stream.")
    }
}
