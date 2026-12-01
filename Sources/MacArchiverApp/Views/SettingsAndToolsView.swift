import AppKit
import MacArchiverCore
import SwiftUI

struct SettingsAndToolsView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        TabView(selection: $state.settingsTab) {
            generalTabContent(state: state)
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }
                .tag(SettingsTab.general)

            toolsTabContent(state: state)
                .tabItem {
                    Label("Formats & Tools", systemImage: "wrench.and.screwdriver")
                }
                .tag(SettingsTab.tools)

            finderTabContent(state: state)
                .tabItem {
                    Label("Finder", systemImage: "folder.badge.gearshape")
                }
                .tag(SettingsTab.finder)
        }
        .frame(width: 620, height: 595)
        .background(MacArchiverTheme.windowGradient)
        .onAppear {
            state.refreshTools()
            state.refreshFinderStatuses()
        }
    }

    @ViewBuilder
    private func generalTabContent(state: AppState) -> some View {
        @Bindable var bindable = state
        let defaultFormats = ArchiveFormat.creatableFormats.filter { $0 != .appleEncryptedArchive }

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Appearance
                VStack(alignment: .leading, spacing: 10) {
                    Label("Appearance", systemImage: "circle.lefthalf.filled")
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)

                    HStack {
                        Text("Theme Mode")
                            .font(.subheadline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Picker("Theme Mode", selection: $bindable.appearanceMode) {
                            ForEach(AppearanceMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 310)
                    }

                    Text("Follow System tracks macOS Light and Dark appearance automatically. Use the top-bar Sun/Moon button to toggle Light and Dark at any time.")
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }
                .padding(14)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                // Compression Defaults
                VStack(alignment: .leading, spacing: 12) {
                    Label("Compression Defaults", systemImage: "archivebox")
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)

                    HStack {
                        Text("Default Archive Format")
                            .font(.subheadline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Picker("Default Archive Format", selection: $bindable.defaultFormat) {
                            ForEach(defaultFormats) { format in
                                Text(format.displayName).tag(format)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 240)
                    }

                    HStack {
                        Text("Default Compression Level")
                            .font(.subheadline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Picker("Default Compression Level", selection: $bindable.defaultCompressionLevel) {
                            ForEach(CompressionLevel.allCases) { level in
                                Text(level.displayName).tag(level)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 280)
                    }

                    EtchedDivider(.horizontal)

                    Toggle(isOn: $bindable.defaultExcludeMacMetadata) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Exclude .DS_Store & macOS Metadata")
                                .font(.subheadline)
                                .foregroundStyle(MacArchiverTheme.textPrimary)
                            Text("Skips resource forks and Finder metadata files in new archives.")
                                .font(.caption)
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                    }
                    .toggleStyle(.switch)

                    Toggle(isOn: $bindable.defaultPreserveSymlinks) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Preserve Symbolic Links")
                                .font(.subheadline)
                                .foregroundStyle(MacArchiverTheme.textPrimary)
                            Text("Stores symlinks as links instead of copying referenced targets.")
                                .font(.caption)
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                }
                .padding(14)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                // Extraction & Completion
                VStack(alignment: .leading, spacing: 12) {
                    Label("Extraction & Completion", systemImage: "doc.zipper")
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)

                    HStack {
                        Text("When Destination Exists")
                            .font(.subheadline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Picker("Overwrite Policy", selection: $bindable.defaultOverwritePolicy) {
                            ForEach(OverwritePolicy.allCases) { policy in
                                Text(policy.displayName).tag(policy)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 240)
                    }

                    Toggle(isOn: $bindable.defaultSmartEnclosingFolder) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Smart Enclosing Folder")
                                .font(.subheadline)
                                .foregroundStyle(MacArchiverTheme.textPrimary)
                            Text("Automatically creates a subfolder when extracting archives with multiple top-level items.")
                                .font(.caption)
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                    }
                    .toggleStyle(.switch)

                    Toggle(isOn: $bindable.autoRevealAfterCompletion) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Reveal Result in Finder on Completion")
                                .font(.subheadline)
                                .foregroundStyle(MacArchiverTheme.textPrimary)
                            Text("Highlights the newly created archive or extracted folder automatically when finished.")
                                .font(.caption)
                                .foregroundStyle(MacArchiverTheme.textSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                }
                .padding(14)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                HStack {
                    Spacer()
                    Button("Reset Defaults") {
                        state.resetSettingsToDefaults()
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func toolsTabContent(state: AppState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Built-in summary card
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Built-in macOS Formats", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Text("Zero Install")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.green)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.green.opacity(0.14), in: Capsule())
                    }
                    Text("ZIP (AES-256 / ZipCrypto), TAR.ZST, TAR.GZ, TAR.XZ, TAR.BZ2, TAR, GZIP, BZIP2, Apple Archive (.aar / .aea), unencrypted 7Z, ISO, CPIO, and XAR work natively out of the box.")
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }
                .padding(12)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                // Optional CLI tools
                ForEach(ExternalToolKind.allCases) { kind in
                    let status = state.toolSnapshot.status(for: kind)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 10) {
                            Image(systemName: status.isInstalled ? "checkmark.circle.fill" : "circle.dashed")
                                .font(.title3)
                                .foregroundStyle(status.isInstalled ? .green : .orange)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(kind.displayName)
                                        .font(.headline)
                                        .foregroundStyle(MacArchiverTheme.textPrimary)
                                    Text(status.installSource)
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(status.isInstalled ? .green : .orange)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background((status.isInstalled ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                                }
                                Text(kind.purposeDescription)
                                    .font(.caption)
                                    .foregroundStyle(MacArchiverTheme.textSecondary)
                                if let path = status.executableURL?.path {
                                    Text("\(path)\(status.version.map { " • \($0)" } ?? "")")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(MacArchiverTheme.textTertiary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                            Spacer()
                        }

                        if !status.isInstalled {
                            HStack(spacing: 8) {
                                if state.toolSnapshot.hasHomebrew {
                                    Button {
                                        state.installToolWithHomebrew(kind)
                                    } label: {
                                        if state.installingTool == kind {
                                            HStack(spacing: 6) {
                                                ProgressView().controlSize(.mini)
                                                Text("Installing…")
                                            }
                                        } else {
                                            Label("Install with Homebrew", systemImage: "arrow.down.circle.fill")
                                        }
                                    }
                                    .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))
                                    .disabled(state.installingTool != nil)
                                }

                                Button {
                                    state.copyToClipboard(kind.brewInstallCommand)
                                } label: {
                                    Label("Copy Command", systemImage: "doc.on.doc")
                                }
                                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                                Button {
                                    state.importToolBinary(kind)
                                } label: {
                                    Label("Locate Binary…", systemImage: "folder")
                                }
                                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                                if let url = URL(string: kind.downloadURLString) {
                                    Button {
                                        NSWorkspace.shared.open(url)
                                    } label: {
                                        Label("Website", systemImage: "safari")
                                    }
                                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))
                }

                if state.installingTool != nil && !state.toolInstallLog.isEmpty {
                    ScrollView {
                        Text(state.toolInstallLog)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(MacArchiverTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 90)
                    .padding(8)
                    .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 8))
                }

                if let err = state.toolInstallError, state.installingTool == nil {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(20)
        }
    }

    @ViewBuilder
    private func finderTabContent(state: AppState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Open With & Dock Drop", systemImage: "doc.zipper")
                        .font(.headline)
                        .foregroundStyle(MacArchiverTheme.textPrimary)

                    Text("MacArchiver registers for .zip, .tar.zst, .tar.gz, .tar.xz, .tar.bz2, .tar, .gz, .bz2, .7z, .rar, .aar, .aea, and macarchiver:// handoff links.")
                        .font(.caption)
                        .foregroundStyle(MacArchiverTheme.textSecondary)

                    HStack {
                        Button("Re-register App with Finder") {
                            state.registerCurrentAppBundleWithFinder()
                        }
                        .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                        Text("Bundle: \(Bundle.main.bundleURL.lastPathComponent)")
                            .font(.caption2)
                            .foregroundStyle(MacArchiverTheme.textTertiary)
                    }
                }
                .padding(12)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Finder Quick Actions (~/Library/Services)", systemImage: "bolt.circle.fill")
                            .font(.headline)
                            .foregroundStyle(MacArchiverTheme.textPrimary)
                        Spacer()
                        Text(state.finderManager.areAllQuickActionsInstalled ? "All Installed" : "Not Installed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(state.finderManager.areAllQuickActionsInstalled ? .green : .orange)
                    }

                    ForEach(state.quickActionStatuses) { status in
                        HStack(spacing: 10) {
                            Image(systemName: status.isInstalled ? "checkmark.circle.fill" : "circle.dashed")
                                .foregroundStyle(status.isInstalled ? .green : MacArchiverTheme.textTertiary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(status.definition.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(MacArchiverTheme.textPrimary)
                                Text(status.definition.description)
                                    .font(.caption)
                                    .foregroundStyle(MacArchiverTheme.textSecondary)
                            }
                            Spacer()
                        }
                    }

                    HStack(spacing: 10) {
                        Button("Install / Update Quick Actions") {
                            state.installQuickActions()
                        }
                        .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))

                        Button("Remove Quick Actions", role: .destructive) {
                            state.uninstallQuickActions()
                        }
                        .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                        .disabled(!state.quickActionStatuses.contains(where: \.isInstalled))

                        Spacer()

                        Button("Extensions Settings…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                    }
                    .padding(.top, 4)
                }
                .padding(12)
                .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(MacArchiverTheme.borderSubtle, lineWidth: 1))
            }
            .padding(20)
        }
    }
}
