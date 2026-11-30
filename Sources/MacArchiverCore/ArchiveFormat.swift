import Foundation

public enum FormatCategory: String, CaseIterable, Identifiable, Sendable {
    case popularNative
    case unixNative
    case appleNative
    case enhancedOptional
    case extractOnly

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .popularNative: return "Built-in — Popular"
        case .unixNative: return "Built-in — Unix & Stream"
        case .appleNative: return "Built-in — Apple Native"
        case .enhancedOptional: return "Optional Tool-Enhanced"
        case .extractOnly: return "Inspect & Extract Only"
        }
    }
}

public struct FormatGuide: Sendable, Equatable {
    public let bestFor: String
    public let summary: String
    public let speed: String
    public let sizeRatio: String
    public let compatibility: String

    public init(
        bestFor: String,
        summary: String,
        speed: String,
        sizeRatio: String,
        compatibility: String
    ) {
        self.bestFor = bestFor
        self.summary = summary
        self.speed = speed
        self.sizeRatio = sizeRatio
        self.compatibility = compatibility
    }
}

public struct FormatCapabilities: Sendable, Equatable {
    public let supportsMultiFile: Bool
    public let supportsCompressionLevel: Bool
    public let supportsEncryption: Bool
    public let requiresToolForCreation: ExternalToolKind?
    public let requiresToolForEncryption: ExternalToolKind?
    public let supportsHeaderEncryption: Bool
    public let supportsSplitArchives: Bool
    public let supportsMacMetadataExclusion: Bool
    public let supportsKeyfile: Bool

    public init(
        supportsMultiFile: Bool,
        supportsCompressionLevel: Bool,
        supportsEncryption: Bool,
        requiresToolForCreation: ExternalToolKind? = nil,
        requiresToolForEncryption: ExternalToolKind? = nil,
        supportsHeaderEncryption: Bool = false,
        supportsSplitArchives: Bool = false,
        supportsMacMetadataExclusion: Bool = true,
        supportsKeyfile: Bool = false
    ) {
        self.supportsMultiFile = supportsMultiFile
        self.supportsCompressionLevel = supportsCompressionLevel
        self.supportsEncryption = supportsEncryption
        self.requiresToolForCreation = requiresToolForCreation
        self.requiresToolForEncryption = requiresToolForEncryption
        self.supportsHeaderEncryption = supportsHeaderEncryption
        self.supportsSplitArchives = supportsSplitArchives
        self.supportsMacMetadataExclusion = supportsMacMetadataExclusion
        self.supportsKeyfile = supportsKeyfile
    }
}

public enum ArchiveFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case zip
    case tarZst
    case tarGz
    case tarXz
    case tarBz2
    case tar
    case gzip
    case bzip2
    case appleArchive
    case appleEncryptedArchive
    case sevenZip
    case rar
    case iso
    case cpio
    case xar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .zip: return "ZIP Archive"
        case .tarZst: return "TAR + Zstd"
        case .tarGz: return "TAR + Gzip"
        case .tarXz: return "TAR + XZ"
        case .tarBz2: return "TAR + Bzip2"
        case .tar: return "TAR Archive"
        case .gzip: return "Gzip Stream"
        case .bzip2: return "Bzip2 Stream"
        case .appleArchive: return "Apple Archive"
        case .appleEncryptedArchive: return "Apple Encrypted"
        case .sevenZip: return "7-Zip"
        case .rar: return "RAR Archive"
        case .iso: return "ISO Disc Image"
        case .cpio: return "CPIO Archive"
        case .xar: return "XAR Archive"
        }
    }

    public var shortBadge: String {
        switch self {
        case .zip: return "ZIP"
        case .tarZst: return "ZST"
        case .tarGz: return "TGZ"
        case .tarXz: return "XZ"
        case .tarBz2: return "TBZ"
        case .tar: return "TAR"
        case .gzip: return "GZ"
        case .bzip2: return "BZ2"
        case .appleArchive: return "AAR"
        case .appleEncryptedArchive: return "AEA"
        case .sevenZip: return "7Z"
        case .rar: return "RAR"
        case .iso: return "ISO"
        case .cpio: return "CPIO"
        case .xar: return "XAR"
        }
    }

    public var primaryExtension: String {
        switch self {
        case .zip: return "zip"
        case .tarZst: return "tar.zst"
        case .tarGz: return "tar.gz"
        case .tarXz: return "tar.xz"
        case .tarBz2: return "tar.bz2"
        case .tar: return "tar"
        case .gzip: return "gz"
        case .bzip2: return "bz2"
        case .appleArchive: return "aar"
        case .appleEncryptedArchive: return "aea"
        case .sevenZip: return "7z"
        case .rar: return "rar"
        case .iso: return "iso"
        case .cpio: return "cpio"
        case .xar: return "xar"
        }
    }

    public var allExtensions: [String] {
        switch self {
        case .zip: return ["zip"]
        case .tarZst: return ["tar.zst", "tzst"]
        case .tarGz: return ["tar.gz", "tgz"]
        case .tarXz: return ["tar.xz", "txz"]
        case .tarBz2: return ["tar.bz2", "tbz2", "tbz"]
        case .tar: return ["tar"]
        case .gzip: return ["gz"]
        case .bzip2: return ["bz2"]
        case .appleArchive: return ["aar", "yaa"]
        case .appleEncryptedArchive: return ["aea"]
        case .sevenZip: return ["7z"]
        case .rar: return ["rar"]
        case .iso: return ["iso"]
        case .cpio: return ["cpio"]
        case .xar: return ["xar", "pkg"]
        }
    }

    public var subtitle: String {
        switch self {
        case .zip: return "Universal • AES-256 & ZipCrypto"
        case .tarZst: return "Ultra-fast modern Zstd tarball"
        case .tarGz: return "Standard Unix / web tarball"
        case .tarXz: return "High-ratio LZMA2 tarball"
        case .tarBz2: return "Classic Bzip2 tarball"
        case .tar: return "Uncompressed tape archive"
        case .gzip: return "Single-file Gzip stream"
        case .bzip2: return "Single-file Bzip2 stream"
        case .appleArchive: return "Fast multi-threaded macOS native"
        case .appleEncryptedArchive: return "Apple Scrypt + AES-CTR encrypted"
        case .sevenZip: return "High ratio • 7zz adds AES-256"
        case .rar: return "RAR format (unar / rar optional)"
        case .iso: return "Read & extract disc images"
        case .cpio: return "Read & extract CPIO archives"
        case .xar: return "Read & extract XAR packages"
        }
    }

    public var guide: FormatGuide {
        switch self {
        case .zip:
            return FormatGuide(
                bestFor: "Sharing Everywhere",
                summary: "Opens natively on macOS, Windows, and Linux. Supports strong WinZip AES-256 encryption, legacy ZipCrypto, Keyfiles, and split parts.",
                speed: "Fast",
                sizeRatio: "Good",
                compatibility: "macOS, Win, Linux"
            )
        case .tarZst:
            return FormatGuide(
                bestFor: "Fast Backups & Dev",
                summary: "Modern Zstandard tarball built into macOS. Compresses and extracts dramatically faster than Gzip while producing smaller files.",
                speed: "Ultra Fast",
                sizeRatio: "High",
                compatibility: "macOS & Linux"
            )
        case .tarGz:
            return FormatGuide(
                bestFor: "Servers & Web",
                summary: "Classic Unix archive format supported by virtually every server, CI runner, and macOS/Linux system. Preserves Unix permissions and symlinks.",
                speed: "Fast",
                sizeRatio: "Good",
                compatibility: "macOS, Linux, BSD"
            )
        case .tarXz:
            return FormatGuide(
                bestFor: "Smallest Tarballs",
                summary: "Uses multi-threaded LZMA2 compression for maximum space savings on source trees and software releases, at the cost of slower compression.",
                speed: "Slow",
                sizeRatio: "Maximum",
                compatibility: "macOS & Linux"
            )
        case .tarBz2:
            return FormatGuide(
                bestFor: "Legacy Unix",
                summary: "Older high-ratio tarball format. Usually compresses slightly tighter than Gzip, though TAR+Zstd and TAR+XZ are faster or smaller today.",
                speed: "Moderate",
                sizeRatio: "High",
                compatibility: "macOS & Linux"
            )
        case .tar:
            return FormatGuide(
                bestFor: "Instant Bundling",
                summary: "Bundles folders and files into a single stream with zero compression overhead—ideal for already-compressed media or fast local transfers.",
                speed: "Instant",
                sizeRatio: "None",
                compatibility: "Universal Unix"
            )
        case .gzip:
            return FormatGuide(
                bestFor: "Single Log / File",
                summary: "Compresses one individual file directly without a folder container. For multiple files or folders, use TAR+Gzip (.tar.gz) instead.",
                speed: "Fast",
                sizeRatio: "Good",
                compatibility: "Universal Unix"
            )
        case .bzip2:
            return FormatGuide(
                bestFor: "Single File Ratio",
                summary: "Compresses one individual file with tighter compression than Gzip. For folders or multiple files, switch to TAR+Bzip2 (.tar.bz2).",
                speed: "Moderate",
                sizeRatio: "High",
                compatibility: "Universal Unix"
            )
        case .appleArchive:
            return FormatGuide(
                bestFor: "macOS Native",
                summary: "Apple's modern multi-threaded format. Preserves macOS extended attributes, permissions, and symlinks at peak Apple Silicon speed.",
                speed: "Ultra Fast",
                sizeRatio: "High",
                compatibility: "macOS Only"
            )
        case .appleEncryptedArchive:
            return FormatGuide(
                bestFor: "macOS Vault",
                summary: "Apple's encrypted archive using Scrypt + AES-CTR with encrypted headers. Requires ≥20-character password or a Keyfile.",
                speed: "Fast",
                sizeRatio: "High",
                compatibility: "macOS Only"
            )
        case .sevenZip:
            return FormatGuide(
                bestFor: "Maximum Ratio & Vault",
                summary: "Top-tier LZMA2 compression. Works natively unencrypted via bsdtar; installing 7zz unlocks AES-256 encryption, hidden filenames, and splits.",
                speed: "Moderate",
                sizeRatio: "Maximum",
                compatibility: "Cross-Platform"
            )
        case .rar:
            return FormatGuide(
                bestFor: "RAR Compatibility",
                summary: "Proprietary archive format. Extracts basic RAR3 natively; install unar for RAR5/encrypted extraction or rar (cask) to create .rar archives.",
                speed: "Moderate",
                sizeRatio: "High",
                compatibility: "Win, macOS, Linux"
            )
        case .iso:
            return FormatGuide(
                bestFor: "Disc Images",
                summary: "Standard optical disc image format supported natively for inspecting and extracting contents.",
                speed: "Fast",
                sizeRatio: "None",
                compatibility: "Universal"
            )
        case .cpio:
            return FormatGuide(
                bestFor: "Unix Packages",
                summary: "Classic Unix archive format commonly used inside system installers and initramfs bundles.",
                speed: "Fast",
                sizeRatio: "None",
                compatibility: "Unix / macOS"
            )
        case .xar:
            return FormatGuide(
                bestFor: "macOS Packages",
                summary: "Extensible archive format used inside macOS .pkg installers, supported natively for inspection and extraction.",
                speed: "Fast",
                sizeRatio: "Good",
                compatibility: "macOS / Unix"
            )
        }
    }

    public var category: FormatCategory {
        switch self {
        case .zip, .tarZst, .tarGz, .tarXz:
            return .popularNative
        case .tarBz2, .tar, .gzip, .bzip2:
            return .unixNative
        case .appleArchive, .appleEncryptedArchive:
            return .appleNative
        case .sevenZip, .rar:
            return .enhancedOptional
        case .iso, .cpio, .xar:
            return .extractOnly
        }
    }

    public var canCreate: Bool {
        switch self {
        case .iso, .cpio, .xar:
            return false
        default:
            return true
        }
    }

    public static var creatableFormats: [ArchiveFormat] {
        allCases.filter(\.canCreate)
    }

    public static var allKnownExtensions: [String] {
        var list: [String] = []
        for fmt in allCases {
            list.append(contentsOf: fmt.allExtensions)
        }
        return list
    }

    public func capabilities(with tools: ToolRegistrySnapshot) -> FormatCapabilities {
        switch self {
        case .zip:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: true,
                supportsHeaderEncryption: false,
                supportsSplitArchives: true,
                supportsMacMetadataExclusion: true,
                supportsKeyfile: true
            )
        case .tarZst, .tarGz, .tarXz, .tarBz2:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: false,
                supportsMacMetadataExclusion: true
            )
        case .tar:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: false,
                supportsEncryption: false,
                supportsMacMetadataExclusion: true
            )
        case .gzip, .bzip2:
            return FormatCapabilities(
                supportsMultiFile: false,
                supportsCompressionLevel: true,
                supportsEncryption: false,
                supportsMacMetadataExclusion: false
            )
        case .appleArchive:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: true, // Auto-upgrades to .aea when enabled
                supportsHeaderEncryption: true,
                supportsMacMetadataExclusion: true,
                supportsKeyfile: true
            )
        case .appleEncryptedArchive:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: true,
                supportsHeaderEncryption: true,
                supportsMacMetadataExclusion: true,
                supportsKeyfile: true
            )
        case .sevenZip:
            let has7zz = tools.isInstalled(.sevenZip)
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: true,
                requiresToolForCreation: nil, // Native unencrypted via bsdtar
                requiresToolForEncryption: has7zz ? nil : .sevenZip,
                supportsHeaderEncryption: has7zz,
                supportsSplitArchives: has7zz,
                supportsMacMetadataExclusion: true,
                supportsKeyfile: true
            )
        case .rar:
            let canCreate = tools.canCreateRar
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: true,
                supportsEncryption: true,
                requiresToolForCreation: canCreate ? nil : .rar,
                requiresToolForEncryption: canCreate ? nil : .rar,
                supportsHeaderEncryption: canCreate,
                supportsSplitArchives: canCreate,
                supportsMacMetadataExclusion: true,
                supportsKeyfile: true
            )
        case .iso, .cpio, .xar:
            return FormatCapabilities(
                supportsMultiFile: true,
                supportsCompressionLevel: false,
                supportsEncryption: false,
                supportsMacMetadataExclusion: false
            )
        }
    }

    public static func detect(url: URL) -> ArchiveFormat? {
        let lowerName = url.lastPathComponent.lowercased()

        // 1. Compound extensions must be checked before single extensions
        if lowerName.hasSuffix(".tar.zst") || lowerName.hasSuffix(".tzst") { return .tarZst }
        if lowerName.hasSuffix(".tar.gz") || lowerName.hasSuffix(".tgz") { return .tarGz }
        if lowerName.hasSuffix(".tar.xz") || lowerName.hasSuffix(".txz") { return .tarXz }
        if lowerName.hasSuffix(".tar.bz2") || lowerName.hasSuffix(".tbz2") || lowerName.hasSuffix(".tbz") { return .tarBz2 }

        // 2. Single extensions
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "zip": return .zip
        case "tar": return .tar
        case "gz": return .gzip
        case "bz2": return .bzip2
        case "aar", "yaa": return .appleArchive
        case "aea": return .appleEncryptedArchive
        case "7z": return .sevenZip
        case "rar": return .rar
        case "iso": return .iso
        case "cpio": return .cpio
        case "xar", "pkg": return .xar
        default: break
        }

        // 3. Magic-byte fallback
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let header = (try? handle.read(upToCount: 16)) ?? Data()
        let bytes = [UInt8](header)
        guard !bytes.isEmpty else { return nil }

        if bytes.starts(with: [0x50, 0x4B, 0x03, 0x04]) || bytes.starts(with: [0x50, 0x4B, 0x05, 0x06]) {
            return .zip
        }
        if bytes.starts(with: [0x37, 0x7A, 0xBC, 0xAF, 0x27, 0x1C]) {
            return .sevenZip
        }
        if bytes.starts(with: [0x52, 0x61, 0x72, 0x21, 0x1A, 0x07]) {
            return .rar
        }
        if bytes.starts(with: [0x28, 0xB5, 0x2F, 0xFD]) {
            return .tarZst
        }
        if bytes.starts(with: [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00]) {
            return .tarXz
        }
        if bytes.starts(with: [0x1F, 0x8B]) {
            return .gzip
        }
        if bytes.starts(with: [0x42, 0x5A, 0x68]) {
            return .bzip2
        }
        if bytes.starts(with: [0x41, 0x45, 0x41, 0x31]) { // "AEA1"
            return .appleEncryptedArchive
        }
        if bytes.starts(with: [0x59, 0x41, 0x41, 0x31]) || bytes.starts(with: [0x41, 0x41, 0x30, 0x31]) {
            return .appleArchive
        }
        if bytes.starts(with: [0x78, 0x61, 0x72, 0x21]) { // "xar!"
            return .xar
        }
        return nil
    }

    public static func replacingExtension(of filename: String, with format: ArchiveFormat) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty ? "Archive" : trimmed
        let lower = base.lowercased()

        // Sort longest suffixes first so `.tar.gz` strips before `.gz`
        let knownSuffixes = allKnownExtensions
            .map { ".\($0)" }
            .sorted { $0.count > $1.count }

        var stem = base
        for suffix in knownSuffixes where lower.hasSuffix(suffix) {
            stem = String(base.dropLast(suffix.count))
            break
        }
        if stem.isEmpty {
            stem = "Archive"
        }
        return "\(stem).\(format.primaryExtension)"
    }
}
