import AppKit
import MacZipCore
import SwiftUI
import UniformTypeIdentifiers

struct ExtractView: View {
    @Environment(AppState.self) private var appState
    @State private var isDropTargeted = false
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            if let summary = state.archiveSummary, let archiveURL = state.archiveURL {
                archiveHeader(summary: summary, archiveURL: archiveURL, state: state)
                EtchedDivider(.horizontal)
                archiveFilterBar(summary: summary, state: state)
                EtchedDivider(.horizontal)
                archiveContentBrowser(summary: summary, state: state)
                EtchedDivider(.horizontal)
                extractionFooter(summary: summary, state: state)
            } else {
                emptyArchiveDropZone(state: state)
            }
        }
        .background(MacZipTheme.inspectorFill)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            DropURLHelper.extractFileURLs(from: providers) { urls in
                if let zipURL = urls.first(where: { $0.pathExtension.lowercased() == "zip" }) ?? urls.first {
                    Task {
                        await state.loadArchive(zipURL)
                    }
                }
            }
            return true
        }
    }

    @ViewBuilder
    private func emptyArchiveDropZone(state: AppState) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MacZipTheme.dropWellFill)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? MacZipTheme.icyBlue : Color.white.opacity(0.14),
                            style: StrokeStyle(lineWidth: isDropTargeted ? 2.2 : 1.4, dash: [8, 6])
                        )
                )
                .shadow(color: isDropTargeted ? MacZipTheme.icyBlue.opacity(0.28) : .clear, radius: 14)

            VStack(spacing: 18) {
                if let heroImage = AppAssets.image(named: "hero_extract") {
                    Image(nsImage: heroImage)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 210, height: 210)
                        .shadow(color: MacZipTheme.icyBlue.opacity(0.14), radius: 22, y: 8)
                } else {
                    Image(systemName: "doc.zipper")
                        .font(.system(size: 72))
                        .foregroundStyle(MacZipTheme.icyBlue)
                }

                VStack(spacing: 6) {
                    Text("Drop a .zip Archive Here.\nInspect or Extract Instantly!")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(MacZipTheme.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)

                    Text("Supports standard ZIP, legacy ZipCrypto, and AES-256 encrypted archives.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MacZipTheme.textSecondary)
                }

                Button {
                    state.pickArchiveToOpen()
                } label: {
                    Label("Open .zip Archive...", systemImage: "folder.badge.plus")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))

                if !state.recentArchives.isEmpty {
                    VStack(spacing: 8) {
                        Text("RECENT ARCHIVES")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(MacZipTheme.textTertiary)

                        HStack(spacing: 8) {
                            ForEach(state.recentArchives.prefix(4), id: \.self) { recent in
                                Button {
                                    Task {
                                        await state.loadArchive(recent)
                                    }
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
            if let badge = AppAssets.image(named: "zip_badge_icon") {
                Image(nsImage: badge)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 44)
            } else {
                Image(nsImage: NSWorkspace.shared.icon(forFile: archiveURL.path))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(archiveURL.lastPathComponent)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MacZipTheme.textPrimary)
                        .lineLimit(1)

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
                .foregroundStyle(MacZipTheme.textSecondary)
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
        .background(MacZipTheme.cardFill.opacity(0.6))
    }

    @ViewBuilder
    private func encryptionBadge(for kind: ArchiveEncryptionKind) -> some View {
        let isEncrypted = kind.isEncrypted
        let tint: Color = isEncrypted ? (kind.isAES ? .green : .orange) : MacZipTheme.textSecondary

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
                        .foregroundStyle(MacZipTheme.textSecondary)
                    TextField("Search archive entries…", text: $bindableState.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MacZipTheme.textPrimary)
                        .focused($isSearchFocused)
                    if !bindableState.searchQuery.isEmpty {
                        Button {
                            bindableState.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(MacZipTheme.textSecondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .frame(maxWidth: 320)

            Spacer()

            Text("\(state.selectedEntryIDs.count) selected")
                .font(.system(size: 11.5))
                .foregroundStyle(MacZipTheme.textSecondary)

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
                        .foregroundStyle(MacZipTheme.textTertiary)
                    Text("This archive is empty.")
                        .foregroundStyle(MacZipTheme.textSecondary)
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
        .background(MacZipTheme.dropWellFill)
    }

    @ViewBuilder
    private func extractionFooter(summary: ArchiveSummary, state: AppState) -> some View {
        @Bindable var bindableState = state

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Text("Extract to:")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(MacZipTheme.textSecondary)

                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .font(.caption)
                            .foregroundStyle(MacZipTheme.icyBlue)
                        Text(bindableState.extractDestination.path)
                            .font(.system(size: 11.5))
                            .foregroundStyle(MacZipTheme.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(MacZipTheme.recessedFill, in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Color.white.opacity(0.09), lineWidth: 1))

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
                        .foregroundStyle(MacZipTheme.textPrimary)

                    if let folderPreview = bindableState.resolvedExtractFolderPreview {
                        Text("→ /\(folderPreview)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MacZipTheme.icyBlueBright)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(MacZipTheme.icyBlue.opacity(0.14), in: Capsule())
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
        .background(MacZipTheme.inspectorFill)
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
                    .foregroundStyle(isSelected ? MacZipTheme.icyBlueBright : MacZipTheme.textTertiary)
            }
            .buttonStyle(.borderless)

            Image(nsImage: iconForItem(name: node.name, isDirectory: node.isDirectory))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)

            Text(node.name)
                .font(.system(size: 13))
                .foregroundStyle(MacZipTheme.textPrimary)
                .lineLimit(1)

            if node.isEncrypted {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(MacZipTheme.icyBlue)
            }

            Spacer()

            if node.isDirectory {
                Text("\(node.fileCount) \(node.fileCount == 1 ? "item" : "items")")
                    .font(.caption)
                    .foregroundStyle(MacZipTheme.textTertiary)
            } else if let entry = node.entry, let ratio = entry.compressionRatioPercent {
                Text(String(format: "%.0f%%", ratio))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(MacZipTheme.textSecondary)
                    .frame(width: 44, alignment: .trailing)
            }

            Text(ByteCountFormatter.string(fromByteCount: node.totalUncompressedSize, countStyle: .file))
                .font(.caption.monospacedDigit())
                .foregroundStyle(MacZipTheme.textSecondary)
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
                    .foregroundStyle(isSelected ? MacZipTheme.icyBlueBright : MacZipTheme.textTertiary)
            }
            .buttonStyle(.borderless)

            Image(nsImage: iconForItem(name: entry.name, isDirectory: entry.isDirectory))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(entry.name)
                    .font(.system(size: 13))
                    .foregroundStyle(MacZipTheme.textPrimary)
                    .lineLimit(1)
                Text(entry.path)
                    .font(.caption2)
                    .foregroundStyle(MacZipTheme.textTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if entry.isEncrypted {
                Image(systemName: "lock.fill")
                    .font(.caption2)
                    .foregroundStyle(MacZipTheme.icyBlue)
            }

            Spacer()

            Text(ByteCountFormatter.string(fromByteCount: entry.uncompressedSize, countStyle: .file))
                .font(.caption.monospacedDigit())
                .foregroundStyle(MacZipTheme.textSecondary)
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
