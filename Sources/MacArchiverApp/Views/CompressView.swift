import AppKit
import MacArchiverCore
import SwiftUI
import UniformTypeIdentifiers

struct CompressView: View {
    @Environment(AppState.self) private var appState
    @State private var isDropTargeted = false
    @FocusState private var isNameFocused: Bool
    @FocusState private var isPasswordFocused: Bool

    var body: some View {
        @Bindable var state = appState

        HStack(spacing: 0) {
            stagingDropCanvas(state: state)
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                .background(MacArchiverTheme.inspectorFill)

            EtchedDivider(.vertical)

            inspectorPanel(state: state)
                .frame(width: 370)
                .frame(maxHeight: .infinity)
                .background(MacArchiverTheme.inspectorFill)
        }
        .onChange(of: state.focusPasswordTrigger) { _, newVal in
            if newVal != nil {
                isPasswordFocused = true
            }
        }
    }

    // MARK: - Left Recessed Obsidian Drop Canvas

    @ViewBuilder
    private func stagingDropCanvas(state: AppState) -> some View {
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

            if state.stagedItems.isEmpty {
                emptyHeroContent(state: state)
            } else {
                populatedQueueContent(state: state)
            }
        }
        .padding(18)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            DropURLHelper.extractFileURLs(from: providers) { urls in
                guard !urls.isEmpty else { return }
                if state.stagedItems.isEmpty, urls.count == 1, ArchiveFormat.detect(url: urls[0]) != nil {
                    Task {
                        await state.loadArchive(urls[0])
                    }
                } else {
                    state.addStagedURLs(urls, replace: false)
                }
            }
            return true
        }
    }

    @ViewBuilder
    private func emptyHeroContent(state: AppState) -> some View {
        VStack(spacing: 18) {
            if let heroImage = AppAssets.image(named: "hero_compress") {
                Image(nsImage: heroImage)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 210, height: 210)
                    .shadow(color: MacArchiverTheme.icyBlue.opacity(0.14), radius: 22, y: 8)
            } else {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(MacArchiverTheme.icyBlue)
            }

            VStack(spacing: 6) {
                Text("Drag Files Here.\nLet's Get Compressing!")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                Text("ZIP, TAR.ZST, TAR.GZ, TAR.XZ, 7Z, Apple Archive & more.")
                    .font(.system(size: 12))
                    .foregroundStyle(MacArchiverTheme.textSecondary)
            }

            HStack(spacing: 12) {
                Button {
                    state.pickFilesToCompress()
                } label: {
                    Label("Choose Files...", systemImage: "plus.circle.fill")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright))

                Button {
                    state.pickArchiveToOpen()
                } label: {
                    Label("Open Existing Archive...", systemImage: "doc.zipper")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle))
            }
            .padding(.top, 4)
        }
        .padding(28)
    }

    @ViewBuilder
    private func populatedQueueContent(state: AppState) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(state.stagedItems.count) \(state.stagedItems.count == 1 ? "Item" : "Items") Staged")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                    Text("Total size: \(ByteCountFormatter.string(fromByteCount: state.totalStagedBytes, countStyle: .file))")
                        .font(.system(size: 11))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }

                Spacer()

                Button("Add More…") {
                    state.pickFilesToCompress()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))

                Button("Clear") {
                    state.clearStagedItems()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            EtchedDivider(.horizontal)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(state.stagedItems) { item in
                        HStack(spacing: 12) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 28, height: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(MacArchiverTheme.textPrimary)
                                    .lineLimit(1)
                                Text(item.url.deletingLastPathComponent().path)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(MacArchiverTheme.textTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            if let size = item.byteSize {
                                Text(ByteCountFormatter.string(fromByteCount: size, countStyle: .file))
                                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                                    .foregroundStyle(MacArchiverTheme.textSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(MacArchiverTheme.recessedFill, in: Capsule())
                            } else {
                                ProgressView().controlSize(.mini)
                            }

                            Button {
                                state.removeStagedItem(item)
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(MacArchiverTheme.textTertiary)
                            }
                            .buttonStyle(.borderless)
                            .help("Remove from queue")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                        )
                    }
                }
                .padding(14)
            }
        }
    }

    // MARK: - Right Gunmetal Inspector

    @ViewBuilder
    private func inspectorPanel(state: AppState) -> some View {
        @Bindable var bindableState = state
        let caps = state.currentCapabilities

        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    // OUTPUT SECTION
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SectionHeaderLabel("OUTPUT SECTION")
                            Spacer()
                            Text(state.selectedFormat.displayName)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(MacArchiverTheme.icyBlueBright)
                        }

                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 8) {
                                GlowingFieldContainer(isFocused: isNameFocused) {
                                    TextField("Archive Name", text: Binding(
                                        get: { bindableState.archiveName },
                                        set: { newVal in
                                            bindableState.archiveName = newVal
                                            bindableState.hasCustomArchiveName = true
                                        }
                                    ))
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(MacArchiverTheme.textPrimary)
                                    .focused($isNameFocused)
                                }

                                Text("Destination")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(MacArchiverTheme.textSecondary)
                            }

                            FormatBadgePicker()
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(MacArchiverTheme.icyBlue.opacity(0.85))
                            Text(bindableState.destinationDirectory.path)
                                .font(.system(size: 11.5))
                                .foregroundStyle(MacArchiverTheme.textPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer()
                            Button("Choose...") {
                                bindableState.pickCompressDestination()
                            }
                            .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                        )
                    }

                    EtchedDivider(.horizontal)

                    // COMPRESSION SECTION
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeaderLabel("COMPRESSION SECTION")
                        MachinedCompressionSlider(
                            level: $bindableState.compressionLevel,
                            format: state.selectedFormat,
                            isEnabled: caps.supportsCompressionLevel
                        )
                    }

                    EtchedDivider(.horizontal)

                    // ENCRYPTION SECTION
                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            SectionHeaderLabel("ENCRYPTION")
                            Spacer()
                            if caps.supportsEncryption {
                                TactilePillToggle(isOn: $bindableState.encryptionEnabled, thumbSystemImage: "lock.fill")
                            } else {
                                Button("Use ZIP / AEA") {
                                    state.selectFormat(.zip)
                                    state.encryptionEnabled = true
                                }
                                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                            }
                        }

                        if !caps.supportsEncryption {
                            Text("\(state.selectedFormat.displayName) does not support password encryption. Switch to ZIP, 7Z (7zz), or Apple Encrypted (.aea).")
                                .font(.system(size: 11))
                                .foregroundStyle(MacArchiverTheme.textTertiary)
                        } else {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Advanced Security")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(MacArchiverTheme.textPrimary)
                                    Text("(Optional)")
                                        .font(.system(size: 10))
                                        .foregroundStyle(MacArchiverTheme.textTertiary)
                                }

                                Spacer()

                                if caps.supportsKeyfile {
                                    Button {
                                        if bindableState.keyfileURL != nil {
                                            bindableState.keyfileURL = nil
                                        } else {
                                            bindableState.pickKeyfileForCompress()
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: bindableState.keyfileURL != nil ? "key.fill" : "lock.doc")
                                                .font(.system(size: 10.5))
                                            Text(bindableState.keyfileURL?.lastPathComponent ?? "Keyfile")
                                                .font(.system(size: 11, weight: .medium))
                                                .lineLimit(1)
                                            if bindableState.keyfileURL != nil {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 9, weight: .bold))
                                            }
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .foregroundStyle(bindableState.keyfileURL != nil ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textSecondary)
                                        .background(
                                            bindableState.keyfileURL != nil ? MacArchiverTheme.icyBlue.opacity(0.14) : MacArchiverTheme.recessedFill,
                                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(bindableState.keyfileURL != nil ? MacArchiverTheme.icyBlue.opacity(0.55) : MacArchiverTheme.borderSubtle, lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .frame(maxWidth: 115)
                                }

                                if state.selectedFormat == .zip {
                                    Menu {
                                        Button {
                                            bindableState.encryptionMode = .aes256
                                        } label: {
                                            Label("AES-256 (Recommended)", systemImage: bindableState.encryptionMode == .aes256 ? "checkmark" : "")
                                        }
                                        Button {
                                            bindableState.encryptionMode = .zipCrypto
                                        } label: {
                                            Label("ZipCrypto (Finder Legacy)", systemImage: bindableState.encryptionMode == .zipCrypto ? "checkmark" : "")
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: "shield.lefthalf.filled")
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(MacArchiverTheme.icyBlue)
                                            Text(bindableState.encryptionMode.shortName)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(MacArchiverTheme.textPrimary)
                                        }
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                                        )
                                    }
                                    .menuStyle(.borderlessButton)
                                } else {
                                    Text(state.selectedFormat == .appleEncryptedArchive || state.selectedFormat == .appleArchive ? "Scrypt" : "AES-256")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(MacArchiverTheme.icyBlueBright)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1)
                                        )
                                }
                            }

                            if let missing = state.compressMissingTool {
                                MissingToolCardView(tool: missing, reason: missing.purposeDescription)
                            } else if bindableState.encryptionEnabled || state.selectedFormat == .appleEncryptedArchive {
                                VStack(alignment: .leading, spacing: 8) {
                                    GlowingFieldContainer(isFocused: isPasswordFocused) {
                                        HStack {
                                            if bindableState.showPasswordPlaintext {
                                                TextField("Password", text: $bindableState.password)
                                                    .textFieldStyle(.plain)
                                                    .focused($isPasswordFocused)
                                            } else {
                                                SecureField("Password", text: $bindableState.password)
                                                    .textFieldStyle(.plain)
                                                    .focused($isPasswordFocused)
                                            }
                                            Button {
                                                bindableState.showPasswordPlaintext.toggle()
                                            } label: {
                                                Image(systemName: bindableState.showPasswordPlaintext ? "eye.slash" : "eye")
                                                    .font(.caption)
                                                    .foregroundStyle(MacArchiverTheme.textSecondary)
                                            }
                                            .buttonStyle(.borderless)
                                        }
                                    }

                                    GlowingFieldContainer {
                                        if bindableState.showPasswordPlaintext {
                                            TextField("Confirm Password", text: $bindableState.confirmPassword)
                                                .textFieldStyle(.plain)
                                        } else {
                                            SecureField("Confirm Password", text: $bindableState.confirmPassword)
                                                .textFieldStyle(.plain)
                                        }
                                    }

                                    if caps.supportsHeaderEncryption && (state.selectedFormat == .sevenZip || state.selectedFormat == .rar) {
                                        OptionToggleRow(
                                            isOn: $bindableState.encryptFileNames,
                                            title: "Encrypt Filenames (Headers)",
                                            systemImage: "eye.slash"
                                        )
                                    }

                                    PasswordStrengthView(password: bindableState.password)

                                    if !bindableState.confirmPassword.isEmpty && bindableState.password != bindableState.confirmPassword {
                                        Label("Passwords do not match", systemImage: "exclamationmark.circle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.red)
                                    }
                                }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }

                    EtchedDivider(.horizontal)

                    // OPTIONS SECTION
                    VStack(alignment: .leading, spacing: 11) {
                        SectionHeaderLabel("OPTIONS")

                        if caps.supportsMacMetadataExclusion {
                            OptionToggleRow(
                                isOn: $bindableState.excludeMacMetadata,
                                title: "Exclude .DS_Store & __MACOSX",
                                systemImage: "trash"
                            )
                        }

                        OptionToggleRow(
                            isOn: $bindableState.preserveSymlinks,
                            title: "Preserve symbolic links",
                            systemImage: "link"
                        )

                        if caps.supportsSplitArchives {
                            OptionToggleRow(
                                isOn: $bindableState.splitEnabled,
                                title: "Split Size",
                                systemImage: "chart.pie.fill"
                            )

                            if bindableState.splitEnabled {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 6) {
                                        SplitPresetPill(label: "100 MB", isSelected: isSplitTagSelected(bindableState, "100m")) {
                                            bindableState.splitSize = .mb100
                                        }
                                        SplitPresetPill(label: "700 MB", isSelected: isSplitTagSelected(bindableState, "700m")) {
                                            bindableState.splitSize = .mb700
                                        }
                                        SplitPresetPill(label: "4 GB", isSelected: isSplitTagSelected(bindableState, "4g")) {
                                            bindableState.splitSize = .gb4
                                        }
                                        SplitPresetPill(label: "Custom", isSelected: isSplitTagSelected(bindableState, "custom")) {
                                            bindableState.splitSize = .custom(bindableState.customSplitMB)
                                        }
                                    }

                                    if case .custom = bindableState.splitSize {
                                        HStack(spacing: 8) {
                                            Text("Part Size (MB):")
                                                .font(.caption)
                                                .foregroundStyle(MacArchiverTheme.textSecondary)
                                            GlowingFieldContainer {
                                                TextField("500", value: $bindableState.customSplitMB, format: .number)
                                                    .textFieldStyle(.plain)
                                                    .frame(width: 64)
                                            }
                                        }
                                    }

                                    if state.selectedFormat == .zip && bindableState.encryptionEnabled && bindableState.encryptionMode == .aes256 {
                                        Label("Split ZIP requires ZipCrypto or Unencrypted.", systemImage: "exclamationmark.triangle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .padding(.leading, 54)
                            }
                        }
                    }
                }
                .padding(18)
            }

            EtchedDivider(.horizontal)

            VStack(spacing: 8) {
                if let validation = state.compressValidationMessage, !state.stagedItems.isEmpty {
                    Text(validation)
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }

                PrimaryArchiveCTAButton(
                    title: state.effectiveEncryptionMode.requiresPassword
                        ? "Create Encrypted \(state.selectedFormat.shortBadge)"
                        : "Create \(state.selectedFormat.shortBadge) Archive",
                    systemImage: state.effectiveEncryptionMode.requiresPassword ? "lock.doc.fill" : "doc.zipper",
                    isEnabled: state.canCreateArchive
                ) {
                    state.startCompression()
                }
            }
            .padding(16)
        }
    }

    private func isSplitTagSelected(_ state: AppState, _ tag: String) -> Bool {
        switch (state.effectiveSplitSize, tag) {
        case (.mb100, "100m"), (.mb700, "700m"), (.gb4, "4g"), (.custom, "custom"):
            return true
        default:
            return false
        }
    }
}

private struct SectionHeaderLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.8)
            .foregroundStyle(MacArchiverTheme.textSecondary)
    }
}

private struct OptionToggleRow: View {
    @Binding var isOn: Bool
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 10) {
            TactilePillToggle(isOn: $isOn)

            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(MacArchiverTheme.textPrimary)
                .lineLimit(1)

            Spacer()

            Image(systemName: systemImage)
                .font(.system(size: 12.5))
                .foregroundStyle(isOn ? MacArchiverTheme.icyBlue : MacArchiverTheme.textTertiary)
        }
    }
}

private struct SplitPresetPill: View {
    let label: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? MacArchiverTheme.icyBlueBright : MacArchiverTheme.textSecondary)
                .background(
                    isSelected ? MacArchiverTheme.icyBlue.opacity(0.16) : MacArchiverTheme.recessedFill,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isSelected ? MacArchiverTheme.icyBlue.opacity(0.6) : MacArchiverTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
