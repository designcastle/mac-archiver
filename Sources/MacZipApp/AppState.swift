import AppKit
import Foundation
import MacZipCore
import Observation
import UniformTypeIdentifiers

public enum AppMode: String, CaseIterable, Identifiable, Sendable {
    case compress
    case extract

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .compress: return "Create New Archive"
        case .extract: return "Inspect & Extract"
        }
    }

    public var symbolName: String {
        switch self {
        case .compress: return "archivebox"
        case .extract: return "doc.zipper"
        }
    }
}

public enum PasswordPromptPurpose: Equatable, Sendable {
    case extractAll
    case extractSelected
    case testIntegrity
    case extractHere(URL)

    public var title: String {
        switch self {
        case .extractAll: return "Unlock Archive"
        case .extractSelected: return "Unlock Selected Files"
        case .testIntegrity: return "Verify Encrypted Archive"
        case .extractHere: return "Extract Here"
        }
    }

    public var actionButtonTitle: String {
        switch self {
        case .extractAll, .extractHere: return "Extract"
        case .extractSelected: return "Extract Selected"
        case .testIntegrity: return "Verify"
        }
    }
}

public struct StagedInputItem: Identifiable, Hashable, Sendable {
    public let url: URL
    public let name: String
    public let isDirectory: Bool
    public var byteSize: Int64?

    public var id: String { url.path }
}

public struct ConsoleEntry: Identifiable, Hashable, Sendable {
    public let id = UUID()
    public let timestamp: Date
    public let kind: Kind
    public let text: String

    public enum Kind: Sendable {
        case command
        case output
        case info
        case error
    }
}

public struct StatusBanner: Identifiable, Equatable, Sendable {
    public enum Style: Sendable {
        case success
        case info
        case error
    }

    public let id = UUID()
    public let style: Style
    public let title: String
    public let detail: String?
    public let revealURL: URL?
}

@Observable
@MainActor
public final class AppState {
    public static let shared = AppState()

    private let engine = ArchiveEngine()
    public let finderManager = FinderIntegrationManager()

    // Navigation & Sheets
    public var mode: AppMode = .compress
    public var showConsole: Bool = false
    public var showFinderSheet: Bool = false

    // Compress State
    public var stagedItems: [StagedInputItem] = []
    public var archiveName: String = "Archive.zip"
    public var destinationDirectory: URL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser
    public var hasCustomArchiveName: Bool = false
    public var hasCustomDestination: Bool = false
    public var compressionLevel: CompressionLevel = .balanced
    public var encryptionEnabled: Bool = false
    public var encryptionMode: EncryptionMode = .aes256
    public var password: String = ""
    public var confirmPassword: String = ""
    public var keyfileURL: URL? = nil
    public var showPasswordPlaintext: Bool = false
    public var excludeMacMetadata: Bool = true
    public var preserveSymlinks: Bool = true
    public var splitEnabled: Bool = false {
        didSet {
            if splitEnabled && splitSize == .off {
                splitSize = .mb100
            } else if !splitEnabled {
                splitSize = .off
            }
        }
    }
    public var splitSize: SplitSizeOption = .off
    public var customSplitMB: Int = 500
    public var focusPasswordTrigger: UUID? = nil

    // Extract State
    public var archiveURL: URL? = nil
    public var archiveSummary: ArchiveSummary? = nil
    public var recentArchives: [URL] = []
    public var searchQuery: String = ""
    public var selectedEntryIDs: Set<String> = []
    public var extractDestination: URL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        ?? FileManager.default.homeDirectoryForCurrentUser
    public var smartEnclosingFolder: Bool = true
    public var overwritePolicy: OverwritePolicy = .skip

    // Password Sheet State
    public var showPasswordSheet: Bool = false
    public var passwordPromptPurpose: PasswordPromptPurpose = .extractAll
    public var promptPassword: String = ""
    public var promptKeyfileURL: URL? = nil
    public var passwordErrorMessage: String? = nil

    // Operation / Progress State
    public var isBusy: Bool = false
    public var busyTitle: String = ""
    public var busyDetail: String = ""
    public var progressFraction: Double? = nil
    public var activeTask: Task<Void, Never>? = nil

    // Banner & Console
    public var banner: StatusBanner? = nil
    public var consoleEntries: [ConsoleEntry] = []

    // Finder Quick Actions status
    public var quickActionStatuses: [QuickActionStatus] = []

    private init() {
        refreshFinderStatuses()
    }

    // MARK: - Computed Properties

    public var totalStagedBytes: Int64 {
        stagedItems.reduce(Int64(0)) { $0 + ($1.byteSize ?? 0) }
    }

    public var effectiveEncryptionMode: EncryptionMode {
        encryptionEnabled ? encryptionMode : .none
    }

    public var effectiveSplitSize: SplitSizeOption {
        guard splitEnabled else { return .off }
        if case .custom = splitSize {
            return .custom(max(1, customSplitMB))
        }
        return splitSize == .off ? .mb100 : splitSize
    }

    public var compressValidationMessage: String? {
        if stagedItems.isEmpty {
            return "Add files or folders to compress."
        }
        if archiveName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Enter an archive name."
        }
        if encryptionEnabled {
            if password.isEmpty && keyfileURL == nil {
                return "Enter a password or attach a keyfile."
            }
            if !password.isEmpty && password != confirmPassword {
                return "Passwords do not match."
            }
            if encryptionMode == .aes256 && effectiveSplitSize != .off {
                return "Split archives require ZipCrypto or Unencrypted mode."
            }
        }
        return nil
    }

    public var canCreateArchive: Bool {
        !isBusy && compressValidationMessage == nil
    }

    public var resolvedArchiveOutputURL: URL {
        var cleaned = archiveName.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            cleaned = "Archive.zip"
        }
        if !cleaned.lowercased().hasSuffix(".zip") {
            cleaned += ".zip"
        }
        return destinationDirectory.appendingPathComponent(cleaned)
    }

    public var resolvedExtractFolderPreview: String? {
        guard let archiveURL, let archiveSummary else { return nil }
        if smartEnclosingFolder && archiveSummary.hasMultipleTopLevelItems {
            return archiveURL.deletingPathExtension().lastPathComponent
        }
        return nil
    }

    public var filteredFlatEntries: [ArchiveEntry] {
        guard let summary = archiveSummary else { return [] }
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty {
            return summary.entries
        }
        return summary.entries.filter { $0.path.localizedCaseInsensitiveContains(query) }
    }

    public var statusSummaryText: String {
        if isBusy {
            return busyDetail.isEmpty ? busyTitle : busyDetail
        }
        switch mode {
        case .compress:
            if stagedItems.isEmpty {
                return "Ready to Archive"
            }
            let sizeText = ByteCountFormatter.string(fromByteCount: totalStagedBytes, countStyle: .file)
            return "\(stagedItems.count) \(stagedItems.count == 1 ? "File" : "Files") | \(sizeText)"
        case .extract:
            guard let summary = archiveSummary else {
                return "No Archive Loaded"
            }
            let sizeText = ByteCountFormatter.string(fromByteCount: summary.archiveFileSize, countStyle: .file)
            return "\(summary.fileCount) \(summary.fileCount == 1 ? "File" : "Files") | \(sizeText)"
        }
    }

    public var statusRingProgress: Double {
        if isBusy {
            return progressFraction ?? 0.35
        }
        switch mode {
        case .compress:
            guard !stagedItems.isEmpty else { return 0.06 }
            return min(1.0, max(0.18, Double(stagedItems.count) / 10.0))
        case .extract:
            guard let summary = archiveSummary else { return 0.06 }
            return summary.savingsPercent > 0 ? max(0.2, min(1.0, summary.savingsPercent / 100.0)) : 0.75
        }
    }

    // MARK: - Staging Files for Compression

    public func addStagedURLs(_ urls: [URL], replace: Bool = false) {
        let fm = FileManager.default
        if replace {
            stagedItems.removeAll()
            hasCustomArchiveName = false
            hasCustomDestination = false
        }

        var existingPaths = Set(stagedItems.map(\.url.path))
        var newlyAdded: [StagedInputItem] = []

        for rawURL in urls {
            let url = rawURL.standardizedFileURL
            guard fm.fileExists(atPath: url.path) else { continue }
            guard existingPaths.insert(url.path).inserted else { continue }

            var isDir: ObjCBool = false
            fm.fileExists(atPath: url.path, isDirectory: &isDir)
            let item = StagedInputItem(
                url: url,
                name: url.lastPathComponent,
                isDirectory: isDir.boolValue,
                byteSize: isDir.boolValue ? nil : Self.singleFileSize(url)
            )
            stagedItems.append(item)
            newlyAdded.append(item)
        }

        updateDefaultArchiveNaming()

        let dirURLs = newlyAdded.filter(\.isDirectory).map(\.url)
        if !dirURLs.isEmpty {
            Task.detached(priority: .utility) {
                var computed: [String: Int64] = [:]
                for dir in dirURLs {
                    computed[dir.path] = Self.directorySize(dir)
                }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    for idx in self.stagedItems.indices {
                        if let size = computed[self.stagedItems[idx].url.path] {
                            self.stagedItems[idx].byteSize = size
                        }
                    }
                }
            }
        }
    }

    public func removeStagedItem(_ item: StagedInputItem) {
        stagedItems.removeAll { $0.id == item.id }
        if stagedItems.isEmpty {
            hasCustomArchiveName = false
            hasCustomDestination = false
        }
        updateDefaultArchiveNaming()
    }

    public func clearStagedItems() {
        stagedItems.removeAll()
        hasCustomArchiveName = false
        hasCustomDestination = false
        archiveName = "Archive.zip"
    }

    private func updateDefaultArchiveNaming() {
        guard !stagedItems.isEmpty else { return }
        if !hasCustomDestination {
            destinationDirectory = stagedItems[0].url.deletingLastPathComponent()
        }
        if !hasCustomArchiveName {
            if stagedItems.count == 1 {
                let first = stagedItems[0].url
                let base = stagedItems[0].isDirectory
                    ? first.lastPathComponent
                    : first.deletingPathExtension().lastPathComponent
                archiveName = (base.isEmpty ? "Archive" : base) + ".zip"
            } else {
                let parentName = stagedItems[0].url.deletingLastPathComponent().lastPathComponent
                archiveName = (parentName.isEmpty || parentName == "/" ? "Archive" : parentName) + ".zip"
            }
        }
    }

    // MARK: - Archive Loading & Inspection

    public func loadArchive(_ url: URL, destinationOverride: URL? = nil) async {
        let standardized = url.standardizedFileURL
        mode = .extract
        archiveURL = standardized
        searchQuery = ""
        selectedEntryIDs.removeAll()
        banner = nil

        if let destinationOverride {
            extractDestination = destinationOverride
        } else {
            extractDestination = standardized.deletingLastPathComponent()
        }

        if !recentArchives.contains(standardized) {
            recentArchives.insert(standardized, at: 0)
            if recentArchives.count > 6 {
                recentArchives.removeLast(recentArchives.count - 6)
            }
        }

        do {
            appendConsole(kind: .info, text: "Inspecting \(standardized.lastPathComponent)…")
            let summary = try await engine.inspect(archiveURL: standardized)
            self.archiveSummary = summary
            appendConsole(
                kind: .info,
                text: "Loaded \(summary.fileCount) file(s), encryption: \(summary.encryptionKind.displayName)"
            )
        } catch {
            self.archiveSummary = nil
            presentError(error)
        }
    }

    // MARK: - Compress Action

    public func startCompression() {
        guard canCreateArchive else { return }

        let inputs = stagedItems.map(\.url)
        let outputURL = resolvedArchiveOutputURL
        let options = CompressionOptions(
            outputURL: outputURL,
            level: compressionLevel,
            encryption: effectiveEncryptionMode,
            password: encryptionEnabled ? password : "",
            keyfileURL: encryptionEnabled ? keyfileURL : nil,
            excludeMacMetadata: excludeMacMetadata,
            preserveSymlinks: preserveSymlinks,
            splitSize: effectiveSplitSize
        )

        banner = nil
        isBusy = true
        busyTitle = "Creating \(outputURL.lastPathComponent)"
        busyDetail = encryptionEnabled ? "Encrypting with \(encryptionMode.shortName)…" : "Compressing files…"
        progressFraction = 0.05

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let createdURL = try await engine.createArchive(inputs: inputs, options: options) { [weak self] event in
                    Task { @MainActor [weak self] in
                        self?.handleProgressEvent(event)
                    }
                }
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(
                    style: .success,
                    title: "Created \(createdURL.lastPathComponent)",
                    detail: Self.fileSizeDescription(createdURL),
                    revealURL: createdURL
                )
            } catch is CancellationError {
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(style: .info, title: "Compression cancelled", detail: nil, revealURL: nil)
            } catch let error as ArchiveError where error == .cancelled {
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(style: .info, title: "Compression cancelled", detail: nil, revealURL: nil)
            } catch {
                self.isBusy = false
                self.activeTask = nil
                self.presentError(error)
            }
        }
    }

    // MARK: - Extract & Integrity Actions

    public func requestExtractAll() {
        guard let summary = archiveSummary, archiveURL != nil else { return }
        if summary.encryptionKind.isEncrypted {
            openPasswordSheet(for: .extractAll)
        } else {
            runExtraction(selectedPaths: nil, password: nil, keyfileURL: nil)
        }
    }

    public func requestExtractSelected() {
        guard let summary = archiveSummary, archiveURL != nil, !selectedEntryIDs.isEmpty else { return }
        let expandedPaths = expandSelectedEntryPaths(from: summary)
        guard !expandedPaths.isEmpty else { return }

        if summary.encryptionKind.isEncrypted {
            openPasswordSheet(for: .extractSelected)
        } else {
            runExtraction(selectedPaths: expandedPaths, password: nil, keyfileURL: nil)
        }
    }

    public func requestTestIntegrity() {
        guard let summary = archiveSummary, archiveURL != nil else { return }
        if summary.encryptionKind.isEncrypted {
            openPasswordSheet(for: .testIntegrity)
        } else {
            runIntegrityTest(password: nil, keyfileURL: nil)
        }
    }

    public func submitPasswordSheet() {
        guard !promptPassword.isEmpty || promptKeyfileURL != nil else {
            passwordErrorMessage = "Enter a password or attach a keyfile."
            return
        }
        let entered = promptPassword
        let keyfile = promptKeyfileURL
        let purpose = passwordPromptPurpose
        showPasswordSheet = false
        passwordErrorMessage = nil

        switch purpose {
        case .extractAll, .extractHere:
            runExtraction(selectedPaths: nil, password: entered, keyfileURL: keyfile, reopenOnWrongPassword: purpose)
        case .extractSelected:
            if let summary = archiveSummary {
                let paths = expandSelectedEntryPaths(from: summary)
                runExtraction(selectedPaths: paths, password: entered, keyfileURL: keyfile, reopenOnWrongPassword: purpose)
            }
        case .testIntegrity:
            runIntegrityTest(password: entered, keyfileURL: keyfile, reopenOnWrongPassword: purpose)
        }
    }

    private func openPasswordSheet(for purpose: PasswordPromptPurpose, errorMessage: String? = nil) {
        passwordPromptPurpose = purpose
        promptPassword = ""
        passwordErrorMessage = errorMessage
        showPasswordSheet = true
    }

    private func runExtraction(
        selectedPaths: [String]?,
        password: String?,
        keyfileURL: URL?,
        reopenOnWrongPassword: PasswordPromptPurpose? = nil
    ) {
        guard let archiveURL, let summary = archiveSummary else { return }
        let options = ExtractionOptions(
            destinationDirectory: extractDestination,
            overwritePolicy: overwritePolicy,
            smartEnclosingFolder: smartEnclosingFolder,
            selectedEntryPaths: selectedPaths,
            password: password,
            keyfileURL: keyfileURL
        )

        banner = nil
        isBusy = true
        busyTitle = "Extracting \(archiveURL.lastPathComponent)"
        busyDetail = selectedPaths == nil ? "Extracting all items…" : "Extracting \(selectedPaths?.count ?? 0) selected item(s)…"
        progressFraction = 0.05

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let resultURL = try await engine.extractArchive(
                    archiveURL: archiveURL,
                    summary: summary,
                    options: options
                ) { [weak self] event in
                    Task { @MainActor [weak self] in
                        self?.handleProgressEvent(event)
                    }
                }
                self.isBusy = false
                self.activeTask = nil
                self.promptPassword = ""
                self.banner = StatusBanner(
                    style: .success,
                    title: "Extracted to \(resultURL.lastPathComponent)",
                    detail: resultURL.path,
                    revealURL: resultURL
                )
            } catch let error as ArchiveError where error == .incorrectPassword {
                self.isBusy = false
                self.activeTask = nil
                if let purpose = reopenOnWrongPassword ?? (summary.encryptionKind.isEncrypted ? .extractAll : nil) {
                    self.openPasswordSheet(for: purpose, errorMessage: "Incorrect password or keyfile. Please try again.")
                } else {
                    self.presentError(error)
                }
            } catch let error as ArchiveError where error == .cancelled {
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(style: .info, title: "Extraction cancelled", detail: nil, revealURL: nil)
            } catch is CancellationError {
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(style: .info, title: "Extraction cancelled", detail: nil, revealURL: nil)
            } catch {
                self.isBusy = false
                self.activeTask = nil
                self.presentError(error)
            }
        }
    }

    private func runIntegrityTest(
        password: String?,
        keyfileURL: URL?,
        reopenOnWrongPassword: PasswordPromptPurpose? = nil
    ) {
        guard let archiveURL, let summary = archiveSummary else { return }

        banner = nil
        isBusy = true
        busyTitle = "Verifying \(archiveURL.lastPathComponent)"
        busyDetail = "Testing compressed stream & checksums…"
        progressFraction = 0.15

        activeTask = Task { [weak self] in
            guard let self else { return }
            do {
                let res = try await engine.testArchive(
                    archiveURL: archiveURL,
                    summary: summary,
                    password: password,
                    keyfileURL: keyfileURL
                ) { [weak self] event in
                    Task { @MainActor [weak self] in
                        self?.handleProgressEvent(event)
                    }
                }
                self.isBusy = false
                self.activeTask = nil
                self.promptPassword = ""
                self.banner = StatusBanner(
                    style: .success,
                    title: "Archive Integrity Passed",
                    detail: res.message,
                    revealURL: nil
                )
            } catch let error as ArchiveError where error == .incorrectPassword {
                self.isBusy = false
                self.activeTask = nil
                if let purpose = reopenOnWrongPassword ?? (summary.encryptionKind.isEncrypted ? .testIntegrity : nil) {
                    self.openPasswordSheet(for: purpose, errorMessage: "Incorrect password or keyfile. Please try again.")
                } else {
                    self.presentError(error)
                }
            } catch let error as ArchiveError where error == .cancelled {
                self.isBusy = false
                self.activeTask = nil
                self.banner = StatusBanner(style: .info, title: "Verification cancelled", detail: nil, revealURL: nil)
            } catch {
                self.isBusy = false
                self.activeTask = nil
                self.presentError(error)
            }
        }
    }

    public func cancelActiveOperation() {
        activeTask?.cancel()
        appendConsole(kind: .info, text: "Cancellation requested…")
    }

    // MARK: - Selection Helpers

    public func toggleSelection(for node: ArchiveTreeNode) {
        let isCurrentlySelected = selectedEntryIDs.contains(node.id)
        if isCurrentlySelected {
            selectedEntryIDs.remove(node.id)
            if let children = node.children {
                for child in children {
                    deselectRecursively(child)
                }
            }
        } else {
            selectedEntryIDs.insert(node.id)
            if let children = node.children {
                for child in children {
                    selectRecursively(child)
                }
            }
        }
    }

    private func selectRecursively(_ node: ArchiveTreeNode) {
        selectedEntryIDs.insert(node.id)
        if let children = node.children {
            for child in children {
                selectRecursively(child)
            }
        }
    }

    private func deselectRecursively(_ node: ArchiveTreeNode) {
        selectedEntryIDs.remove(node.id)
        if let children = node.children {
            for child in children {
                deselectRecursively(child)
            }
        }
    }

    public func selectAllEntries() {
        guard let summary = archiveSummary else { return }
        for node in summary.tree {
            selectRecursively(node)
        }
    }

    public func clearSelection() {
        selectedEntryIDs.removeAll()
    }

    private func expandSelectedEntryPaths(from summary: ArchiveSummary) -> [String] {
        var collected = Set<String>()

        func walk(_ node: ArchiveTreeNode, parentSelected: Bool) {
            let isSelected = parentSelected || selectedEntryIDs.contains(node.id)
            if isSelected, let entry = node.entry {
                collected.insert(entry.path)
            }
            if let children = node.children {
                for child in children {
                    walk(child, parentSelected: isSelected)
                }
            }
        }

        for root in summary.tree {
            walk(root, parentSelected: false)
        }
        for id in selectedEntryIDs {
            if summary.entries.contains(where: { $0.path == id }) {
                collected.insert(id)
            }
        }
        return Array(collected).sorted()
    }

    // MARK: - Finder, Open-With & Services Handoff

    public func handleOpenedURLs(_ urls: [URL]) {
        var fileURLs: [URL] = []
        for url in urls {
            if url.scheme?.lowercased() == "maczip" {
                if let payload = FinderIntegrationManager.parseActionURL(url) {
                    handleFinderAction(payload)
                }
            } else if url.isFileURL {
                fileURLs.append(url)
            }
        }

        if !fileURLs.isEmpty {
            handleOpenedFiles(fileURLs)
        }
    }

    public func handleOpenedFiles(_ urls: [URL]) {
        let standardized = urls.map(\.standardizedFileURL)
        guard !standardized.isEmpty else { return }

        if standardized.count == 1, Self.isZipFile(standardized[0]) {
            Task {
                await loadArchive(standardized[0])
            }
        } else {
            mode = .compress
            addStagedURLs(standardized, replace: false)
        }
        bringAppToFront()
    }

    public func handleFinderAction(_ payload: FinderActionPayload) {
        let urls = payload.paths.map { URL(fileURLWithPath: $0).standardizedFileURL }
        guard !urls.isEmpty else { return }

        bringAppToFront()

        switch payload.action {
        case .compress:
            mode = .compress
            encryptionEnabled = false
            addStagedURLs(urls, replace: true)

        case .compressEncrypt:
            mode = .compress
            encryptionEnabled = true
            encryptionMode = .aes256
            password = ""
            confirmPassword = ""
            addStagedURLs(urls, replace: true)
            focusPasswordTrigger = UUID()

        case .extract:
            if let zipURL = urls.first(where: { Self.isZipFile($0) }) ?? urls.first {
                Task {
                    await loadArchive(zipURL)
                }
            }

        case .extractHere:
            guard let zipURL = urls.first(where: { Self.isZipFile($0) }) ?? urls.first else { return }
            Task {
                let parentDir = zipURL.deletingLastPathComponent()
                await loadArchive(zipURL, destinationOverride: parentDir)
                self.smartEnclosingFolder = true
                guard let summary = self.archiveSummary else { return }
                if summary.encryptionKind.isEncrypted {
                    self.openPasswordSheet(for: .extractHere(zipURL))
                } else {
                    self.runExtraction(selectedPaths: nil, password: nil, keyfileURL: nil)
                }
            }
        }
    }

    // MARK: - Finder Integration Management

    public func refreshFinderStatuses() {
        quickActionStatuses = finderManager.installedStatuses()
    }

    public func installQuickActions() {
        do {
            try finderManager.installQuickActions(refreshServices: true)
            refreshFinderStatuses()
            banner = StatusBanner(
                style: .success,
                title: "Finder Quick Actions Installed",
                detail: "Right-click any file or .zip in Finder → Quick Actions.",
                revealURL: nil
            )
        } catch {
            presentError(error)
        }
    }

    public func uninstallQuickActions() {
        do {
            try finderManager.uninstallQuickActions(refreshServices: true)
            refreshFinderStatuses()
            banner = StatusBanner(
                style: .info,
                title: "Finder Quick Actions Removed",
                detail: nil,
                revealURL: nil
            )
        } catch {
            presentError(error)
        }
    }

    public func registerCurrentAppBundleWithFinder() {
        let bundleURL = Bundle.main.bundleURL
        Task {
            do {
                if bundleURL.pathExtension == "app" {
                    try await FinderIntegrationManager.registerAppBundle(bundleURL)
                    banner = StatusBanner(
                        style: .success,
                        title: "Registered with Finder",
                        detail: "Open With, Dock Drop, and Services refreshed.",
                        revealURL: nil
                    )
                } else {
                    await FinderIntegrationManager.refreshServicesCache()
                    banner = StatusBanner(
                        style: .info,
                        title: "Services Refreshed",
                        detail: "Build and run dist/Mac Zip.app to register full Open With support.",
                        revealURL: nil
                    )
                }
            } catch {
                presentError(error)
            }
        }
    }

    // MARK: - Native File Pickers & Finder Reveal

    public func pickFilesToCompress() {
        let panel = NSOpenPanel()
        panel.title = "Choose Files or Folders to Compress"
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.resolvesAliases = true
        if panel.runModal() == .OK {
            addStagedURLs(panel.urls, replace: false)
        }
    }

    public func pickCompressDestination() {
        let panel = NSOpenPanel()
        panel.title = "Choose Destination Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = destinationDirectory
        if panel.runModal() == .OK, let url = panel.url {
            destinationDirectory = url
            hasCustomDestination = true
        }
    }

    public func pickKeyfileForCompress() {
        let panel = NSOpenPanel()
        panel.title = "Select Keyfile for Encryption"
        panel.message = "The SHA-256 digest of this file will be combined with your password."
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            keyfileURL = url
            encryptionEnabled = true
        }
    }

    public func pickKeyfileForExtract() {
        let panel = NSOpenPanel()
        panel.title = "Select Keyfile to Unlock Archive"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            promptKeyfileURL = url
        }
    }

    public func pickArchiveToOpen() {
        let panel = NSOpenPanel()
        panel.title = "Open Zip Archive"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip]
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                await loadArchive(url)
            }
        }
    }

    public func pickExtractDestination() {
        let panel = NSOpenPanel()
        panel.title = "Choose Extraction Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = extractDestination
        if panel.runModal() == .OK, let url = panel.url {
            extractDestination = url
        }
    }

    public func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: - Helpers

    private func handleProgressEvent(_ event: ArchiveProgressEvent) {
        switch event {
        case .commandStarted(let cmd):
            appendConsole(kind: .command, text: "$ \(cmd)")
        case .outputLine(let line):
            appendConsole(kind: .output, text: line)
        case .progress(let fraction, let detail):
            if let fraction {
                progressFraction = fraction
            }
            if let detail, !detail.isEmpty {
                busyDetail = detail
            }
        }
    }

    private func appendConsole(kind: ConsoleEntry.Kind, text: String) {
        consoleEntries.append(ConsoleEntry(timestamp: Date(), kind: kind, text: text))
        if consoleEntries.count > 400 {
            consoleEntries.removeFirst(consoleEntries.count - 400)
        }
    }

    public func clearConsole() {
        consoleEntries.removeAll()
    }

    private func presentError(_ error: Error) {
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        appendConsole(kind: .error, text: message)
        banner = StatusBanner(style: .error, title: "Operation Failed", detail: message, revealURL: nil)
    }

    private func bringAppToFront() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.windows.first?.makeKeyAndOrderFront(nil)
    }

    private static func isZipFile(_ url: URL) -> Bool {
        if url.pathExtension.lowercased() == "zip" {
            return true
        }
        if let type = try? url.resourceValues(forKeys: [.contentTypeKey]).contentType {
            return type.conforms(to: .zip)
        }
        return false
    }

    private nonisolated static func singleFileSize(_ url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    private nonisolated static func directorySize(_ url: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               vals.isRegularFile == true {
                total += Int64(vals.fileSize ?? 0)
            }
        }
        return total
    }

    private static func fileSizeDescription(_ url: URL) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = (attrs[.size] as? NSNumber)?.int64Value else {
            return url.path
        }
        return "\(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)) • \(url.deletingLastPathComponent().path)"
    }
}
