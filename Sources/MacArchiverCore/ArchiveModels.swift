import Foundation

public enum EncryptionMode: String, CaseIterable, Identifiable, Sendable {
    case none
    case aes256
    case zipCrypto

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "None"
        case .aes256: return "AES-256 (Recommended)"
        case .zipCrypto: return "ZipCrypto (Legacy)"
        }
    }

    public var shortName: String {
        switch self {
        case .none: return "None"
        case .aes256: return "AES-256"
        case .zipCrypto: return "ZipCrypto"
        }
    }

    public var subtitle: String {
        switch self {
        case .none:
            return "Standard unencrypted archive."
        case .aes256:
            return "Strong WinZip AES-256 encryption via bsdtar. Opens in MacArchiver, Keka, 7-Zip, and WinZip."
        case .zipCrypto:
            return "Legacy PKZIP encryption via zip. Weaker security, but opens natively in Finder and Windows Explorer."
        }
    }

    public var requiresPassword: Bool {
        self != .none
    }
}

public enum CompressionLevel: Int, CaseIterable, Identifiable, Sendable {
    case store = 0
    case fast = 1
    case balanced = 6
    case best = 9

    public var id: Int { rawValue }

    public var displayName: String {
        switch self {
        case .store: return "Store (0)"
        case .fast: return "Fast (1)"
        case .balanced: return "Balanced (6)"
        case .best: return "Best (9)"
        }
    }

    public var shortDescription: String {
        switch self {
        case .store: return "No compression — fastest"
        case .fast: return "Quick compression"
        case .balanced: return "Default speed & size ratio"
        case .best: return "Smallest size — slower"
        }
    }

    public var zstdLevel: Int {
        switch self {
        case .store: return 1
        case .fast: return 3
        case .balanced: return 10
        case .best: return 19
        }
    }

    public var appleArchiveAlgorithm: String {
        switch self {
        case .store: return "none"
        case .fast: return "lz4"
        case .balanced: return "lzfse"
        case .best: return "lzma"
        }
    }
}

public enum SplitSizeOption: Hashable, Identifiable, Sendable {
    case off
    case mb100
    case mb700
    case gb4
    case custom(Int)

    public var id: String {
        switch self {
        case .off: return "off"
        case .mb100: return "100m"
        case .mb700: return "700m"
        case .gb4: return "4g"
        case .custom(let mb): return "custom_\(mb)"
        }
    }

    public var displayName: String {
        switch self {
        case .off: return "Single Archive"
        case .mb100: return "100 MB Splits"
        case .mb700: return "700 MB Splits"
        case .gb4: return "4 GB Splits"
        case .custom(let mb): return "\(mb) MB Splits"
        }
    }

    public var zipFlagValue: String? {
        switch self {
        case .off: return nil
        case .mb100: return "100m"
        case .mb700: return "700m"
        case .gb4: return "4g"
        case .custom(let mb):
            let clamped = max(1, mb)
            return "\(clamped)m"
        }
    }

    public static var presets: [SplitSizeOption] {
        [.off, .mb100, .mb700, .gb4]
    }
}

public enum OverwritePolicy: String, CaseIterable, Identifiable, Sendable {
    case skip
    case overwrite

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .skip: return "Skip Existing"
        case .overwrite: return "Overwrite Existing"
        }
    }
}

public struct CompressionOptions: Sendable {
    public var outputURL: URL
    public var format: ArchiveFormat
    public var level: CompressionLevel
    public var encryption: EncryptionMode
    public var password: String
    public var keyfileURL: URL?
    public var encryptFileNames: Bool
    public var excludeMacMetadata: Bool
    public var preserveSymlinks: Bool
    public var splitSize: SplitSizeOption

    public init(
        outputURL: URL,
        format: ArchiveFormat = .zip,
        level: CompressionLevel = .balanced,
        encryption: EncryptionMode = .none,
        password: String = "",
        keyfileURL: URL? = nil,
        encryptFileNames: Bool = false,
        excludeMacMetadata: Bool = true,
        preserveSymlinks: Bool = true,
        splitSize: SplitSizeOption = .off
    ) {
        self.outputURL = outputURL
        self.format = format
        self.level = level
        self.encryption = encryption
        self.password = password
        self.keyfileURL = keyfileURL
        self.encryptFileNames = encryptFileNames
        self.excludeMacMetadata = excludeMacMetadata
        self.preserveSymlinks = preserveSymlinks
        self.splitSize = splitSize
    }
}

public struct ExtractionOptions: Sendable {
    public var destinationDirectory: URL
    public var overwritePolicy: OverwritePolicy
    public var smartEnclosingFolder: Bool
    public var selectedEntryPaths: [String]?
    public var password: String?
    public var keyfileURL: URL?

    public init(
        destinationDirectory: URL,
        overwritePolicy: OverwritePolicy = .skip,
        smartEnclosingFolder: Bool = true,
        selectedEntryPaths: [String]? = nil,
        password: String? = nil,
        keyfileURL: URL? = nil
    ) {
        self.destinationDirectory = destinationDirectory
        self.overwritePolicy = overwritePolicy
        self.smartEnclosingFolder = smartEnclosingFolder
        self.selectedEntryPaths = selectedEntryPaths
        self.password = password
        self.keyfileURL = keyfileURL
    }
}

public enum ArchiveEncryptionKind: String, Sendable, Equatable {
    case none
    case zipCrypto
    case aes128
    case aes192
    case aes256
    case aes256SevenZip
    case appleScrypt
    case rarEncrypted
    case unknownEncrypted

    public var isEncrypted: Bool {
        self != .none
    }

    public var isAES: Bool {
        switch self {
        case .aes128, .aes192, .aes256, .aes256SevenZip, .appleScrypt:
            return true
        case .none, .zipCrypto, .rarEncrypted, .unknownEncrypted:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .none: return "Unencrypted"
        case .zipCrypto: return "ZipCrypto"
        case .aes128: return "AES-128"
        case .aes192: return "AES-192"
        case .aes256: return "AES-256"
        case .aes256SevenZip: return "7z AES-256"
        case .appleScrypt: return "Apple Scrypt AEAD"
        case .rarEncrypted: return "RAR Encrypted"
        case .unknownEncrypted: return "Encrypted"
        }
    }
}

public struct ArchiveEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let path: String
    public let name: String
    public let isDirectory: Bool
    public let uncompressedSize: Int64
    public let compressedSize: Int64
    public let compressionMethod: String
    public let modifiedDate: Date?
    public let permissions: String
    public let isEncrypted: Bool
    public let encryptionKind: ArchiveEncryptionKind

    public init(
        path: String,
        isDirectory: Bool,
        uncompressedSize: Int64,
        compressedSize: Int64,
        compressionMethod: String,
        modifiedDate: Date?,
        permissions: String,
        isEncrypted: Bool,
        encryptionKind: ArchiveEncryptionKind
    ) {
        self.id = path
        self.path = path
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        self.name = (trimmed as NSString).lastPathComponent.isEmpty ? path : (trimmed as NSString).lastPathComponent
        self.isDirectory = isDirectory
        self.uncompressedSize = uncompressedSize
        self.compressedSize = compressedSize
        self.compressionMethod = compressionMethod
        self.modifiedDate = modifiedDate
        self.permissions = permissions
        self.isEncrypted = isEncrypted
        self.encryptionKind = encryptionKind
    }

    public var compressionRatioPercent: Double? {
        guard !isDirectory, uncompressedSize > 0 else { return nil }
        let ratio = (1.0 - (Double(compressedSize) / Double(uncompressedSize))) * 100.0
        return max(-999.0, min(100.0, ratio))
    }
}

public struct ArchiveTreeNode: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let path: String
    public let isDirectory: Bool
    public let entry: ArchiveEntry?
    public let children: [ArchiveTreeNode]?
    public let totalUncompressedSize: Int64
    public let totalCompressedSize: Int64
    public let fileCount: Int
    public let isEncrypted: Bool

    public init(
        id: String,
        name: String,
        path: String,
        isDirectory: Bool,
        entry: ArchiveEntry?,
        children: [ArchiveTreeNode]?,
        totalUncompressedSize: Int64,
        totalCompressedSize: Int64,
        fileCount: Int,
        isEncrypted: Bool
    ) {
        self.id = id
        self.name = name
        self.path = path
        self.isDirectory = isDirectory
        self.entry = entry
        self.children = children
        self.totalUncompressedSize = totalUncompressedSize
        self.totalCompressedSize = totalCompressedSize
        self.fileCount = fileCount
        self.isEncrypted = isEncrypted
    }

    public func allDescendantEntryPaths() -> [String] {
        var result: [String] = []
        if let entry {
            result.append(entry.path)
        }
        if let children {
            for child in children {
                result.append(contentsOf: child.allDescendantEntryPaths())
            }
        }
        return result
    }

    public static func buildTree(from entries: [ArchiveEntry]) -> [ArchiveTreeNode] {
        final class Builder {
            let name: String
            let path: String
            var isDirectory: Bool
            var entry: ArchiveEntry?
            var children: [String: Builder] = [:]

            init(name: String, path: String, isDirectory: Bool) {
                self.name = name
                self.path = path
                self.isDirectory = isDirectory
            }

            func toNode() -> ArchiveTreeNode {
                if children.isEmpty && !isDirectory {
                    let unc = entry?.uncompressedSize ?? 0
                    let cmp = entry?.compressedSize ?? 0
                    return ArchiveTreeNode(
                        id: path,
                        name: name,
                        path: path,
                        isDirectory: false,
                        entry: entry,
                        children: nil,
                        totalUncompressedSize: unc,
                        totalCompressedSize: cmp,
                        fileCount: 1,
                        isEncrypted: entry?.isEncrypted ?? false
                    )
                }

                let sortedChildren = children.values
                    .sorted { lhs, rhs in
                        if lhs.isDirectory != rhs.isDirectory {
                            return lhs.isDirectory && !rhs.isDirectory
                        }
                        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
                    }
                    .map { $0.toNode() }

                let uncSum = sortedChildren.reduce(Int64(0)) { $0 + $1.totalUncompressedSize }
                let cmpSum = sortedChildren.reduce(Int64(0)) { $0 + $1.totalCompressedSize }
                let fCount = sortedChildren.reduce(0) { $0 + $1.fileCount }
                let enc = (entry?.isEncrypted ?? false) || sortedChildren.contains(where: { $0.isEncrypted })

                return ArchiveTreeNode(
                    id: path,
                    name: name,
                    path: path,
                    isDirectory: true,
                    entry: entry,
                    children: sortedChildren,
                    totalUncompressedSize: uncSum,
                    totalCompressedSize: cmpSum,
                    fileCount: fCount,
                    isEncrypted: enc
                )
            }
        }

        let root = Builder(name: "", path: "", isDirectory: true)

        for entry in entries {
            let trimmed = entry.path.hasSuffix("/") ? String(entry.path.dropLast()) : entry.path
            let components = trimmed.split(separator: "/").map(String.init)
            guard !components.isEmpty else { continue }

            var current = root
            var runningPath = ""

            for (idx, component) in components.enumerated() {
                let isLast = (idx == components.count - 1)
                runningPath = runningPath.isEmpty ? component : "\(runningPath)/\(component)"
                let dirFlag = isLast ? entry.isDirectory : true
                let nodePath = dirFlag ? "\(runningPath)/" : runningPath

                if let existing = current.children[component] {
                    if isLast {
                        existing.entry = entry
                        existing.isDirectory = dirFlag
                    } else {
                        existing.isDirectory = true
                    }
                    current = existing
                } else {
                    let child = Builder(name: component, path: entry.path == nodePath ? entry.path : nodePath, isDirectory: dirFlag)
                    if isLast {
                        child.entry = entry
                    }
                    current.children[component] = child
                    current = child
                }
            }
        }

        return root.toNode().children ?? []
    }
}

public struct ArchiveSummary: Sendable {
    public let archiveURL: URL
    public let format: ArchiveFormat
    public let archiveFileSize: Int64
    public let entries: [ArchiveEntry]
    public let tree: [ArchiveTreeNode]
    public let totalUncompressedSize: Int64
    public let totalCompressedSize: Int64
    public let fileCount: Int
    public let directoryCount: Int
    public let encryptionKind: ArchiveEncryptionKind
    public let isHeaderEncrypted: Bool
    public let topLevelItems: [String]

    public var hasMultipleTopLevelItems: Bool {
        topLevelItems.count > 1
    }

    public var savingsPercent: Double {
        guard totalUncompressedSize > 0 else { return 0 }
        let ratio = (1.0 - (Double(totalCompressedSize) / Double(totalUncompressedSize))) * 100.0
        return max(0.0, min(100.0, ratio))
    }

    public init(
        archiveURL: URL,
        format: ArchiveFormat = .zip,
        archiveFileSize: Int64,
        entries: [ArchiveEntry],
        overrideEncryptionKind: ArchiveEncryptionKind? = nil,
        isHeaderEncrypted: Bool = false
    ) {
        self.archiveURL = archiveURL
        self.format = format
        self.archiveFileSize = archiveFileSize
        self.entries = entries
        self.tree = ArchiveTreeNode.buildTree(from: entries)
        self.isHeaderEncrypted = isHeaderEncrypted

        var uncTotal: Int64 = 0
        var cmpTotal: Int64 = 0
        var files = 0
        var dirs = 0
        var detectedEncryption: ArchiveEncryptionKind = overrideEncryptionKind ?? .none
        var topLevelSet = Set<String>()
        var topLevelOrdered: [String] = []

        for entry in entries {
            if entry.isDirectory {
                dirs += 1
            } else {
                files += 1
                uncTotal += entry.uncompressedSize
                cmpTotal += entry.compressedSize
            }

            if overrideEncryptionKind == nil && entry.isEncrypted {
                if entry.encryptionKind.isAES {
                    detectedEncryption = entry.encryptionKind
                } else if detectedEncryption == .none {
                    detectedEncryption = entry.encryptionKind
                }
            }

            let trimmed = entry.path.hasSuffix("/") ? String(entry.path.dropLast()) : entry.path
            if let firstComponent = trimmed.split(separator: "/").first.map(String.init),
               !firstComponent.isEmpty,
               firstComponent != "__MACOSX" {
                if topLevelSet.insert(firstComponent).inserted {
                    topLevelOrdered.append(firstComponent)
                }
            }
        }

        self.totalUncompressedSize = uncTotal
        self.totalCompressedSize = cmpTotal
        self.fileCount = files
        self.directoryCount = dirs
        self.encryptionKind = detectedEncryption
        self.topLevelItems = topLevelOrdered
    }
}

public struct TestIntegrityResult: Sendable {
    public let passed: Bool
    public let entriesChecked: Int
    public let message: String

    public init(passed: Bool, entriesChecked: Int, message: String) {
        self.passed = passed
        self.entriesChecked = entriesChecked
        self.message = message
    }
}

public enum ArchiveProgressEvent: Sendable {
    case commandStarted(String)
    case outputLine(String)
    case progress(Double?, String?)
}

public enum ArchiveError: LocalizedError, Sendable, Equatable {
    case emptyInput
    case fileNotFound(String)
    case passwordRequired
    case incorrectPassword
    case cancelled
    case splitUnsupportedWithAES
    case missingTool(tool: ExternalToolKind, reason: String)
    case unsupportedOperation(String)
    case processFailed(exitCode: Int32, message: String)
    case parseFailed(String)
    case invalidDestination(String)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Select at least one file or folder to archive."
        case .fileNotFound(let path):
            return "File not found: \(path)"
        case .passwordRequired:
            return "A password or keyfile is required for this encrypted archive."
        case .incorrectPassword:
            return "Incorrect password or keyfile. Please try again."
        case .cancelled:
            return "Operation was cancelled."
        case .splitUnsupportedWithAES:
            return "Split ZIP archives require ZipCrypto or Unencrypted mode. Switch to ZipCrypto, turn off splitting, or use 7Z with 7zz."
        case .missingTool(let tool, let reason):
            return "\(tool.displayName) is required: \(reason)"
        case .unsupportedOperation(let detail):
            return detail
        case .processFailed(let exitCode, let message):
            let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "Archive tool exited with status \(exitCode)."
            }
            return "Archive tool failed (exit \(exitCode)): \(trimmed)"
        case .parseFailed(let detail):
            return "Could not inspect archive contents: \(detail)"
        case .invalidDestination(let detail):
            return "Invalid destination: \(detail)"
        }
    }
}

public struct PasswordStrength: Sendable, Equatable {
    public enum Level: Int, Sendable, Equatable {
        case empty = 0
        case weak = 1
        case fair = 2
        case good = 3
        case strong = 4

        public var label: String {
            switch self {
            case .empty: return "Enter Password"
            case .weak: return "Weak"
            case .fair: return "Fair"
            case .good: return "Good"
            case .strong: return "Strong"
            }
        }
    }

    public let level: Level
    public let score: Double

    public static func evaluate(_ password: String) -> PasswordStrength {
        guard !password.isEmpty else {
            return PasswordStrength(level: .empty, score: 0.0)
        }

        var points = 0
        if password.count >= 8 { points += 1 }
        if password.count >= 12 { points += 1 }
        if password.count >= 16 { points += 1 }

        let hasLower = password.rangeOfCharacter(from: .lowercaseLetters) != nil
        let hasUpper = password.rangeOfCharacter(from: .uppercaseLetters) != nil
        let hasDigit = password.rangeOfCharacter(from: .decimalDigits) != nil
        let symbolSet = CharacterSet.alphanumerics.inverted
        let hasSymbol = password.rangeOfCharacter(from: symbolSet) != nil

        let varietyCount = [hasLower, hasUpper, hasDigit, hasSymbol].filter { $0 }.count
        points += max(0, varietyCount - 1)

        switch points {
        case 0...1:
            return PasswordStrength(level: .weak, score: 0.25)
        case 2...3:
            return PasswordStrength(level: .fair, score: 0.50)
        case 4:
            return PasswordStrength(level: .good, score: 0.75)
        default:
            return PasswordStrength(level: .strong, score: 1.0)
        }
    }
}
