import AppKit
import MacArchiverCore
import SwiftUI
import UniformTypeIdentifiers

struct ExtractView: View {
    @Environment(AppState.self) private var appState
    @State private var isDropTargeted = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            if let missingTool = state.extractMissingTool, let archiveURL = state.archiveURL {
                missingToolView(tool: missingTool, reason: state.extractMissingToolReason ?? missingTool.purposeDescription, archiveURL: archiveURL, state: state)
            } else if let summary = state.archiveSummary, let archiveURL = state.archiveURL {
                archiveHeader(summary: summary, archiveURL: archiveURL, state: state)
                EtchedDivider(.horizontal)

                if summary.isHeaderEncrypted && summary.entries.isEmpty {
                    lockedHeadersPrompt(summary: summary, state: state)
                } else {
                    archiveFilterBar(summary: summary, state: state)
                    EtchedDivider(.horizontal)
                    archiveContentBrowser(summary: summary, state: state)
                    EtchedDivider(.horizontal)
                    extractionFooter(summary: summary, state: state)
                }
            } else {
                emptyArchiveDropZone(state: state)
            }
        }
        .background(MacArchiverTheme.inspectorFill)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            DropURLHelper.extractFileURLs(from: providers) { urls in
                if let archive = urls.first(where: { ArchiveFormat.detect(url: $0) != nil }) ?? urls.first {
                    Task {
                        await state.loadArchive(archive)
                    }
                }
            }
            return true
        }
    }

    @ViewBuilder
    private func missingToolView(tool: ExternalToolKind, reason: String, archiveURL: URL, state: AppState) -> some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text(archiveURL.lastPathComponent)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                Text("An optional external tool is needed to inspect or extract this archive.")
                    .font(.subheadline)
                    .foregroundStyle(MacArchiverTheme.textSecondary)
            }

            MissingToolCardView(tool: tool, reason: reason)
                .frame(maxWidth: 560)

            Button("Open Another Archive...") {
                state.pickArchiveToOpen()
            }
            .buttonStyle(BrushedMetalButtonStyle(variant: .subtle))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .background(MacArchiverTheme.dropWellFill)
    }

    @ViewBuilder
    private func lockedHeadersPrompt(summary: ArchiveSummary, state: AppState) -> some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(MacArchiverTheme.icyBlue.opacity(0.15))
                    .frame(width: 80, height: 80)
                Image(systemName: "lock.doc.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(MacArchiverTheme.icyBlueBright)
            }

            VStack(spacing: 6) {
                Text("Encrypted \(summary.format.displayName) Headers")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                Text("Filenames and contents are encrypted (\(summary.encryptionKind.displayName)). Unlock to inspect or extract.")
                    .font(.subheadline)
                    .foregroundStyle(MacArchiverTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            HStack(spacing: 12) {
                Button {
                    state.requestUnlockHeader()
                } label: {
                    Label("Unlock & Inspect…", systemImage: "key.fill")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))

                Button {
                    state.requestExtractAll()
                } label: {
                    Label("Extract All…", systemImage: "arrow.down.doc.fill")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MacArchiverTheme.dropWellFill)
    }

    @ViewBuilder
    private func emptyArchiveDropZone(state: AppState) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MacArchiverTheme.dropWellFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? MacArchiverTheme.icyBlue : MacArchiverTheme.dashedStroke,
                            style: StrokeStyle(lineWidth: isDropTargeted ? 2.2 : 1.4, dash: [8, 6])
                        )
                )
                .shadow(color: isDropTargeted ? MacArchiverTheme.icyBlue.opacity(0.28) : .clear, radius: 14)

            VStack(spacing: 18) {
                if let heroImage = AppAssets.image(named: "hero_extract") {
                    Image(nsImage: heroImage)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 210, height: 210)
                        .shadow(color: MacArchiverTheme.icyBlue.opacity(0.14), radius: 22, y: 8)
                } else {
                    Image(systemName: "doc.zipper")
                        .font(.system(size: 72))
                        .foregroundStyle(MacArchiverTheme.icyBlue)
                }

                VStack(spacing: 6) {
                    Text("Drop Any Archive Here.\nInspect or Extract Instantly!")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)

                    Text("Supports ZIP, 7Z, TAR.ZST, TAR.GZ, TAR.XZ, TAR.BZ2, GZ, BZ2, AAR, AEA, RAR & ISO.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }

                Button {
                    state.pickArchiveToOpen()
                } label: {
                    Label("Open Archive...", systemImage: "folder.badge.plus")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))

                if !state.recentArchives.isEmpty {
                    VStack(spacing: 8) {
                        Text("RECENT ARCHIVES")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(MacArchiverTheme.textTertiary)

                        HStack(spacing: 8) {
                            ForEach(state.recentArchives.prefix(4), id: \.self) { recent in
                                Button {
                                    Task { await state.loadArchive(recent) }
                                } label: {
                                    Label(recent.lastPathComponent, systemImage: "doc.zipper")
                                        .lineLimit(1)
                                }
                                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                            }
                        }
                    }
                    .padding(.top, 6)
                }
            }
            .padding(28)
        }
        .padding(18)
    }

    @ViewBuilder
    private func archiveHeader(summary: ArchiveSummary, archiveURL: URL, state: AppState) -> some View {
        HStack(spacing: 14) {
            if summary.format == .zip, let badge = AppAssets.image(named: "zip_badge_icon") {
                Image(nsImage: badge)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 44)
            } else {
                Text(summary.format.shortBadge)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(MacArchiverTheme.badgeText)
                    .frame(width: 40, height: 44)
                    .background(
                        LinearGradient(colors: [MacArchiverTheme.badgeBgTop, MacArchiverTheme.badgeBgBottom], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 7)
                    )
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(archiveURL.lastPathComponent)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .lineLimit(1)

                    Text(summary.format.shortBadge)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .foregroundStyle(MacArchiverTheme.icyBlueBright)
                        .background(MacArchiverTheme.icyBlue.opacity(0.14), in: Capsule())

                    encryptionBadge(for: summary.encryptionKind)
                }

                HStack(spacing: 12) {
                    Label("\(summary.fileCount) \(summary.fileCount == 1 ? "file" : "files")", systemImage: "doc")
                    if summary.directoryCount > 0 {
                        Label("\(summary.directoryCount) \(summary.directoryCount == 1 ? "folder" : "folders")", systemImage: "folder")
                    }
                    Text("Uncompressed: \(ByteCountFormatter.string(fromByteCount: summary.totalUncompressedSize, countStyle: .file))")
                    Text("Archive: \(ByteCountFormatter.string(fromByteCount: summary.archiveFileSize, countStyle: .file))")
                    if summary.savingsPercent > 0.5 {
                        Text(String(format: "%.0f%% saved", summary.savingsPercent))
                            .foregroundStyle(.green)
                    }
                }
                .font(.system(size: 11.5))
                .foregroundStyle(MacArchiverTheme.textSecondary)
            }

            Spacer()

            HStack(spacing: 8) {
                Button {
                    state.revealInFinder(archiveURL)
                } label: {
                    Label("Reveal", systemImage: "magnifyingglass")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                Button {
                    state.requestTestIntegrity()
                } label: {
                    Label("Test Integrity", systemImage: "checkmark.shield")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))
                .disabled(state.isBusy)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(MacArchiverTheme.cardFill.opacity(0.6))
    }

    @ViewBuilder
    private func encryptionBadge(for kind: ArchiveEncryptionKind) -> some View {
        let isEncrypted = kind.isEncrypted
        let tint: Color = isEncrypted ? (kind.isAES ? .green : .orange) : MacArchiverTheme.textSecondary

        HStack(spacing: 4) {
            Image(systemName: isEncrypted ? "lock.fill" : "lock.open")
                .font(.caption2)
            Text(kind.displayName)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(tint)
        .background(tint.opacity(0.15), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.4), lineWidth: 0.8))
    }

    @ViewBuilder
    private func archiveFilterBar(summary: ArchiveSummary, state: AppState) -> some View {
        @Bindable var bindableState = state

        HStack(spacing: 12) {
            GlowingFieldContainer(isFocused: isSearchFocused) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                    TextField("Search archive entries…", text: $bindableState.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                        .focused($isSearchFocused)
                    if !bindableState.searchQuery.isEmpty {
                        Button {
                            bindableState.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .frame(maxWidth: 320)

            Spacer()

            Text("\(state.selectedEntryIDs.count) selected")
                .font(.system(size: 11.5))
                .foregroundStyle(MacArchiverTheme.textSecondary)

            Button("Select All") {
                state.selectAllEntries()
            }
            .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
            .disabled(summary.entries.isEmpty)

            Button("Clear") {
                state.clearSelection()
            }
            .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
            .disabled(state.selectedEntryIDs.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func archiveContentBrowser(summary: ArchiveSummary, state: AppState) -> some View {
        Group {
            if summary.entries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.largeTitle)
                        .foregroundStyle(MacArchiverTheme.textTertiary)
                    Text("This archive is empty.")
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !state.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let matches = state.filteredFlatEntries
                List(matches) { entry in
                    ArchiveFlatEntryRow(
                        entry: entry,
                        isSelected: state.selectedEntryIDs.contains(entry.id),
                        onToggle: {
                            if state.selectedEntryIDs.contains(entry.id) {
                                state.selectedEntryIDs.remove(entry.id)
                            } else {
                                state.selectedEntryIDs.insert(entry.id)
                            }
                        }
                    )
                    .listRowBackground(Color.clear)
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            } else {
                List {
                    OutlineGroup(summary.tree, children: \.children) { node in
                        ArchiveTreeRow(
                            node: node,
                            isSelected: state.selectedEntryIDs.contains(node.id),
                            onToggle: {
                                state.toggleSelection(for: node)
                            }
                        )
                        .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .background(MacArchiverTheme.dropWellFill)
    }

    @ViewBuilder
    private func extractionFooter(summary: ArchiveSummary, state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("Extract to:")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MacArchiverTheme.textSecondary)

                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .font(.caption)
                            .foregroundStyle(MacArchiverTheme.icyBlue)
                        Text(bindableState.extractDestination.path)
                            .font(.system(size: 11.5))
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                    Button("Choose...") {
                        bindableState.pickExtractDestination()
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }

                Spacer()

                HStack(spacing: 8) {
                    TactilePillToggle(isOn: $bindableState.smartEnclosingFolder)
                    Text("Smart Folder")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(MacArchiverTheme.textPrimary)

                    if let folderPreview = bindableState.resolvedExtractFolderPreview {
                        Text("→ /\(folderPreview)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MacArchiverTheme.icyBlueBright)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(MacArchiverTheme.icyBlue.opacity(0.14), in: Capsule())
                    }
                }

                Picker("", selection: $bindableState.overwritePolicy) {
                    ForEach(OverwritePolicy.allCases) { policy in
                        Text(policy.displayName).tag(policy)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 230)
            }

            HStack(spacing: 12) {
                Button("Open Another Archive...") {
                    bindableState.pickArchiveToOpen()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle))

                Spacer()

                if !bindableState.selectedEntryIDs.isEmpty {
                    Button {
                        bindableState.requestExtractSelected()
                    } label: {
                        Label("Extract Selected", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .bright))
                    .disabled(bindableState.isBusy)
                }

                PrimaryArchiveCTAButton(
                    title: "Extract All",
                    systemImage: "arrow.down.doc.fill",
                    isEnabled: !bindableState.isBusy && !summary.entries.isEmpty
                ) {
                    bindableState.requestExtractAll()
                }
                .frame(width: 240)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(MacArchiverTheme.inspectorFill)
    }
}

private struct ArchiveTreeRow: View {
    let node: ArchiveTreeNode
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textTertiary)
            }
            .buttonStyle(.borderless)

            Image(nsImage: iconForItem(name: node.name, isDirectory: node.isDirectory))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)

            Text(node.name)
                .font(.system(size: 13))
                .foregroundStyle(MacArchiverTheme.textPrimary)
                .lineLimit(1)

            if node.isEncrypted {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(MacArchiverTheme.icyBlue)
            }

            Spacer()

            if node.isDirectory {
                Text("\(node.fileCount) \(node.fileCount == 1 ? "item" : "items")")
                    .font(.caption)
                    .foregroundStyle(MacArchiverTheme.textTertiary)
            } else if let entry = node.entry, let ratio = entry.compressionRatioPercent {
                Text(String(format: "%.0f%%", ratio))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(MacArchiverTheme.textSecondary)
                    .frame(width: 44, alignment: .trailing)
            }

            Text(ByteCountFormatter.string(fromByteCount: node.totalUncompressedSize, countStyle: .file))
                .font(.caption.monospacedDigit())
                .foregroundStyle(MacArchiverTheme.textSecondary)
                .frame(width: 76, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }
}

private struct ArchiveFlatEntryRow: View {
    let entry: ArchiveEntry
    let isSelected: Bool
    let onToggle: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isSelected ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textTertiary)
            }
            .buttonStyle(.borderless)

            Image(nsImage: iconForItem(name: entry.name, isDirectory: entry.isDirectory))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                    .font(.system(size: 13))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                    .lineLimit(1)
                Text(entry.path)
                    .font(.caption2)
                    .foregroundStyle(MacArchiverTheme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if entry.isEncrypted {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(MacArchiverTheme.icyBlue)
            }

            Spacer()

            Text(ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file))
                .font(.caption.monospacedDigit())
                .foregroundStyle(MacArchiverTheme.textSecondary)
                .frame(width: 76, alignment: .trailing)
        }
    }
}

private func iconForItem(name: String, isDirectory: Bool) -> NSImage {
    if isDirectory {
        return NSWorkspace.shared.icon(for: .folder)
    }
    let ext = (name as NSString).pathExtension
    if !ext.isEmpty, let utType = UTType(filenameExtension: ext) {
        return NSWorkspace.shared.icon(for: utType)
    }
    return NSWorkspace.shared.icon(for: .data)
}
