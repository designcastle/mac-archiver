import AppKit
import Foundation
import MacArchiverCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pendingURLs: [URL] = []
    private var hasFinishedLaunching = false

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        AppState.shared.applyAppearance()
        NSApp.servicesProvider = FinderServicesProvider.shared
        NSUpdateDynamicServices()

        hasFinishedLaunching = true
        if !pendingURLs.isEmpty {
            let urls = pendingURLs
            pendingURLs.removeAll()
            AppState.shared.handleOpenedURLs(urls)
        }
    }

    public func application(_ application: NSApplication, open urls: [URL]) {
        if hasFinishedLaunching {
            AppState.shared.handleOpenedURLs(urls)
        } else {
            pendingURLs.append(contentsOf: urls)
        }
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
public final class FinderServicesProvider: NSObject {
    public static let shared = FinderServicesProvider()

    @objc public func compressFiles(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        handleService(pboard: pboard, action: .compress, error: error)
    }

    @objc public func compressAndEncryptFiles(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        handleService(pboard: pboard, action: .compressEncrypt, error: error)
    }

    @objc public func extractArchive(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        handleService(pboard: pboard, action: .extract, error: error)
    }

    @objc public func extractHere(
        _ pboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        handleService(pboard: pboard, action: .extractHere, error: error)
    }

    private func handleService(
        pboard: NSPasteboard,
        action: FinderActionKind,
        error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        let urls = extractURLs(from: pboard)
        guard !urls.isEmpty else {
            error.pointee = "No files were provided from Finder." as NSString
            return
        }
        AppState.shared.handleFinderAction(FinderActionPayload(action: action, paths: urls.map(\.path)))
    }

    private func extractURLs(from pboard: NSPasteboard) -> [URL] {
        if let urls = pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return urls
        }
        if let paths = pboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            return paths.map { URL(fileURLWithPath: $0) }
        }
        return []
    }
}
