import Foundation

public enum ExternalToolKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case sevenZip
    case unar
    case rar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sevenZip: return "7-Zip (7zz)"
        case .unar: return "The Unarchiver (unar)"
        case .rar: return "RARLAB (rar / unrar)"
        }
    }

    public var binaryNames: [String] {
        switch self {
        case .sevenZip: return ["7zz", "7z"]
        case .unar: return ["unar"]
        case .rar: return ["rar", "unrar"]
        }
    }

    public var primaryBinaryName: String {
        binaryNames[0]
    }

    public var brewFormula: String {
        switch self {
        case .sevenZip: return "sevenzip"
        case .unar: return "unar"
        case .rar: return "rar"
        }
    }

    public var isCask: Bool {
        self == .rar
    }

    public var brewInstallCommand: String {
        isCask ? "brew install --cask \(brewFormula)" : "brew install \(brewFormula)"
    }

    public var downloadURLString: String {
        switch self {
        case .sevenZip: return "https://www.7-zip.org/download.html"
        case .unar: return "https://theunarchiver.com/command-line"
        case .rar: return "https://www.rarlab.com/download.htm"
        }
    }

    public var purposeDescription: String {
        switch self {
        case .sevenZip:
            return "Enables AES-256 encrypted .7z archives, hidden filenames (-mhe), and split .7z volumes."
        case .unar:
            return "Open-source extractor with full support for RAR5 and encrypted .rar archives."
        case .rar:
            return "Proprietary RARLAB CLI required to create .rar archives (and extract encrypted RAR5)."
        }
    }
}

public struct ToolStatus: Identifiable, Sendable, Equatable {
    public let kind: ExternalToolKind
    public let executableURL: URL?
    public let companionURL: URL?
    public let version: String?
    public let installSource: String

    public var id: ExternalToolKind { kind }
    public var isInstalled: Bool { executableURL != nil }
}

public struct ToolRegistrySnapshot: Sendable, Equatable {
    public let homebrewURL: URL?
    public let statuses: [ExternalToolKind: ToolStatus]

    public var hasHomebrew: Bool { homebrewURL != nil }

    public func status(for kind: ExternalToolKind) -> ToolStatus {
        statuses[kind] ?? ToolStatus(kind: kind, executableURL: nil, companionURL: nil, version: nil, installSource: "Not Installed")
    }

    public func isInstalled(_ kind: ExternalToolKind) -> Bool {
        status(for: kind).isInstalled
    }

    public func executable(for kind: ExternalToolKind) -> URL? {
        status(for: kind).executableURL
    }

    public var canCreateRar: Bool {
        guard let url = status(for: .rar).executableURL else { return false }
        return url.lastPathComponent == "rar"
    }

    public var bestRarExtractor: (kind: ExternalToolKind, executable: URL, companion: URL?)? {
        if let unar = status(for: .unar).executableURL {
            return (.unar, unar, status(for: .unar).companionURL)
        }
        if let rar = status(for: .rar).executableURL {
            return (.rar, rar, nil)
        }
        if let rarSecondary = status(for: .rar).companionURL {
            return (.rar, rarSecondary, nil)
        }
        return nil
    }
}

public struct ToolRegistry: Sendable {
    public static let defaultAppBinDirectory: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport.appendingPathComponent("MacArchiver/bin", isDirectory: true)
    }()

    public static let defaultSearchDirectories: [URL] = [
        defaultAppBinDirectory,
        URL(fileURLWithPath: "/opt/homebrew/bin", isDirectory: true),
        URL(fileURLWithPath: "/usr/local/bin", isDirectory: true),
        URL(fileURLWithPath: "/usr/bin", isDirectory: true)
    ]

    public let appBinDirectory: URL
    public let searchDirectories: [URL]

    public init(
        appBinDirectory: URL = ToolRegistry.defaultAppBinDirectory,
        searchDirectories: [URL]? = nil
    ) {
        self.appBinDirectory = appBinDirectory
        self.searchDirectories = searchDirectories ?? ([appBinDirectory] + Self.defaultSearchDirectories.dropFirst())
    }

    public func snapshot() -> ToolRegistrySnapshot {
        let brewURL = findExecutable(named: ["brew"])
        var map: [ExternalToolKind: ToolStatus] = [:]

        for kind in ExternalToolKind.allCases {
            let primary = findExecutable(named: kind.binaryNames)
            let companion: URL?
            switch kind {
            case .unar:
                companion = findExecutable(named: ["lsar"])
            case .rar:
                companion = findExecutable(named: ["unrar"])
            case .sevenZip:
                companion = nil
            }

            let source: String
            if let primary {
                if primary.path.hasPrefix(appBinDirectory.path) {
                    source = "App Local"
                } else if primary.path.hasPrefix("/opt/homebrew") || primary.path.hasPrefix("/usr/local") {
                    source = "Homebrew / Local"
                } else {
                    source = "System"
                }
            } else {
                source = "Not Installed"
            }

            let version = primary.flatMap { readShortVersion(executable: $0, kind: kind) }
            map[kind] = ToolStatus(
                kind: kind,
                executableURL: primary,
                companionURL: companion,
                version: version,
                installSource: source
            )
        }

        return ToolRegistrySnapshot(homebrewURL: brewURL, statuses: map)
    }

    public func installWithHomebrew(
        _ kind: ExternalToolKind,
        onOutput: @escaping @Sendable (String) -> Void = { _ in }
    ) async throws -> ToolStatus {
        let snap = snapshot()
        guard let brewURL = snap.homebrewURL else {
            throw ArchiveError.unsupportedOperation("Homebrew was not found on this Mac.")
        }

        var args = ["install"]
        if kind.isCask {
            args.append("--cask")
        }
        args.append(kind.brewFormula)

        let command = PTYCommand(
            executablePath: brewURL.path,
            arguments: args,
            displayCommand: "\(brewURL.path) \(args.joined(separator: " "))",
            passwords: [],
            failOnExtraPrompt: false
        )

        let result = try await PTYProcessRunner.run(command) { line in
            onOutput(line)
        }

        if result.wasCancelled {
            throw ArchiveError.cancelled
        }
        guard result.exitCode == 0 else {
            let tail = result.output.split(separator: "\n").suffix(6).joined(separator: "\n")
            throw ArchiveError.processFailed(exitCode: result.exitCode, message: tail)
        }

        let updated = snapshot().status(for: kind)
        guard updated.isInstalled else {
            throw ArchiveError.processFailed(
                exitCode: 1,
                message: "Homebrew finished, but \(kind.primaryBinaryName) was not found in \(searchDirectories.map(\.path).joined(separator: ", "))."
            )
        }
        return updated
    }

    @discardableResult
    public func importBinary(from sourceURL: URL, for kind: ExternalToolKind) throws -> URL {
        let fm = FileManager.default
        let source = sourceURL.standardizedFileURL
        guard fm.fileExists(atPath: source.path) else {
            throw ArchiveError.fileNotFound(source.path)
        }

        try fm.createDirectory(at: appBinDirectory, withIntermediateDirectories: true)

        let chosenName: String
        let baseName = source.lastPathComponent.lowercased()
        if kind.binaryNames.contains(baseName) {
            chosenName = baseName
        } else {
            chosenName = kind.primaryBinaryName
        }

        let destination = appBinDirectory.appendingPathComponent(chosenName)
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.copyItem(at: source, to: destination)
        try fm.setAttributes([.posixPermissions: NSNumber(value: Int16(0o755))], ofItemAtPath: destination.path)

        // Remove quarantine flag if downloaded via browser (best-effort)
        let xattrProc = Process()
        xattrProc.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        xattrProc.arguments = ["-d", "com.apple.quarantine", destination.path]
        xattrProc.standardOutput = FileHandle.nullDevice
        xattrProc.standardError = FileHandle.nullDevice
        try? xattrProc.run()
        xattrProc.waitUntilExit()

        guard fm.isExecutableFile(atPath: destination.path) else {
            throw ArchiveError.unsupportedOperation("Selected file is not an executable binary.")
        }
        return destination
    }

    private func findExecutable(named names: [String]) -> URL? {
        let fm = FileManager.default
        for dir in searchDirectories {
            for name in names {
                let candidate = dir.appendingPathComponent(name)
                if fm.isExecutableFile(atPath: candidate.path) {
                    return candidate
                }
            }
        }
        return nil
    }

    private func readShortVersion(executable: URL, kind: ExternalToolKind) -> String? {
        let proc = Process()
        proc.executableURL = executable
        switch kind {
        case .sevenZip: proc.arguments = []
        case .unar: proc.arguments = ["-v"]
        case .rar: proc.arguments = []
        }
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        proc.standardInput = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return nil }
        proc.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8) ?? ""
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return String(trimmed.prefix(48))
            }
        }
        return nil
    }
}
