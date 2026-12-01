import Foundation
import MacArchiverCore
import SwiftUI

@main
struct MacArchiverApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState.shared

    init() {
        if CommandLine.arguments.contains("--install-quick-actions") {
            do {
                try FinderIntegrationManager().installQuickActions(refreshServices: true)
                exit(0)
            } catch {
                fputs("Failed to install Quick Actions: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        if CommandLine.arguments.contains("--uninstall-quick-actions") {
            do {
                try FinderIntegrationManager().uninstallQuickActions(refreshServices: true)
                exit(0)
            } catch {
                fputs("Failed to uninstall Quick Actions: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        if let idx = CommandLine.arguments.firstIndex(of: "--render-screenshots"),
           idx + 1 < CommandLine.arguments.count {
            let dirPath = CommandLine.arguments[idx + 1]
            MainActor.assumeIsolated {
                do {
                    try ScreenshotRenderer.renderAll(to: URL(fileURLWithPath: dirPath))
                    exit(0)
                } catch {
                    fputs("Failed to render screenshots: \(error.localizedDescription)\n", stderr)
                    exit(1)
                }
            }
        }
    }

    var body: some Scene {
        Window("MacArchiver", id: "main") {
            MainWindowView()
                .environment(appState)
                .preferredColorScheme(appState.appearanceMode.preferredColorScheme)
                .frame(minWidth: 900, minHeight: 610)
                .onOpenURL { url in
                    appState.handleOpenedURLs([url])
                }
        }
        .defaultSize(width: 1040, height: 685)
        .windowStyle(.hiddenTitleBar)
        .commands {
            MacArchiverCommands(appState: appState)
        }

        Settings {
            SettingsAndToolsView()
                .environment(appState)
                .preferredColorScheme(appState.appearanceMode.preferredColorScheme)
        }
    }
}

struct MacArchiverCommands: Commands {
    let appState: AppState

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open Archive…") {
                appState.pickArchiveToOpen()
            }
            .keyboardShortcut("o", modifiers: .command)

            Button("Add Files to Archive…") {
                appState.mode = .compress
                appState.pickFilesToCompress()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])

            Divider()

            Button("Create Archive") {
                appState.startCompression()
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(appState.mode != .compress || !appState.canCreateArchive)

            Button("Extract All") {
                appState.requestExtractAll()
            }
            .keyboardShortcut("e", modifiers: .command)
            .disabled(appState.mode != .extract || appState.archiveSummary == nil || appState.isBusy)

            Button("Test Integrity") {
                appState.requestTestIntegrity()
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(appState.mode != .extract || appState.archiveSummary == nil || appState.isBusy)
        }

        CommandGroup(after: .sidebar) {
            Button("Create New Archive") {
                appState.mode = .compress
            }
            .keyboardShortcut("1", modifiers: .command)

            Button("Inspect & Extract") {
                appState.mode = .extract
            }
            .keyboardShortcut("2", modifiers: .command)

            Divider()

            Button(appState.showConsole ? "Hide CLI Console" : "Show CLI Console") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    appState.showConsole.toggle()
                }
            }
            .keyboardShortcut("l", modifiers: .command)
        }
    }
}
