import AppKit
import MacArchiverCore
import SwiftUI

struct MissingToolCardView: View {
    @Environment(AppState.self) private var appState
    let tool: ExternalToolKind
    let reason: String

    private var isInstallingThis: Bool {
        appState.installingTool == tool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.title3)
                    .foregroundStyle(.orange)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(tool.displayName) Required")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(MacArchiverTheme.textPrimary)
                    Text(reason)
                        .font(.system(size: 11.5))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                }
            }

            HStack(spacing: 8) {
                if appState.toolSnapshot.hasHomebrew {
                    Button {
                        appState.installToolWithHomebrew(tool)
                    } label: {
                        if isInstallingThis {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text("Installing via Homebrew…")
                            }
                        } else {
                            Label("Install with Homebrew", systemImage: "arrow.down.circle.fill")
                        }
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .bright, compact: true))
                    .disabled(appState.installingTool != nil)
                }

                Button {
                    appState.copyToClipboard(tool.brewInstallCommand)
                } label: {
                    Label("Copy Command", systemImage: "doc.on.doc")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                Button {
                    appState.importToolBinary(tool)
                } label: {
                    Label("Locate Binary…", systemImage: "folder")
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))

                if let url = URL(string: tool.downloadURLString) {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Download", systemImage: "safari")
                    }
                    .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                }
            }

            if isInstallingThis && !appState.toolInstallLog.isEmpty {
                ScrollView {
                    Text(appState.toolInstallLog)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(MacArchiverTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 80)
                .padding(8)
                .background(MacArchiverTheme.recessedFill, in: RoundedRectangle(cornerRadius: 6))
            }

            if let err = appState.toolInstallError, appState.installingTool == nil {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MacArchiverTheme.cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.45), lineWidth: 1)
        )
    }
}
