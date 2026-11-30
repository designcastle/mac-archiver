import SwiftUI

struct CLIConsoleDrawer: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(spacing: 0) {
            EtchedDivider(.horizontal)

            HStack(spacing: 10) {
                Label("Native CLI Console", systemImage: "terminal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MacArchiverTheme.textPrimary)

                Text("Passwords automatically masked")
                    .font(.caption2)
                    .foregroundStyle(MacArchiverTheme.textTertiary)

                Spacer()

                Button("Clear") {
                    appState.clearConsole()
                }
                .buttonStyle(BrushedMetalButtonStyle(variant: .subtle, compact: true))
                .disabled(appState.consoleEntries.isEmpty)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(MacArchiverTheme.chromeBottom)

            EtchedDivider(.horizontal)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        if appState.consoleEntries.isEmpty {
                            Text("CLI commands (bsdtar, zip, unzip, aa, aea, 7zz, unar) will stream here.")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(MacArchiverTheme.textTertiary)
                                .padding(10)
                        } else {
                            ForEach(appState.consoleEntries) { entry in
                                Text(entry.text)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(color(for: entry.kind))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(entry.id)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .onChange(of: appState.consoleEntries.count) { _, _ in
                    if let last = appState.consoleEntries.last {
                        withAnimation(.easeOut(duration: 0.15)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
            .frame(height: 150)
            .background(MacArchiverTheme.recessedFill)
        }
    }

    private func color(for kind: ConsoleEntry.Kind) -> Color {
        switch kind {
        case .command: return MacArchiverTheme.icyBlueBright
        case .output: return MacArchiverTheme.textPrimary
        case .info: return MacArchiverTheme.textSecondary
        case .error: return .red
        }
    }
}
