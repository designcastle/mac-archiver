import AppKit
import Foundation

public enum AppAssets {
    public static func image(named name: String) -> NSImage? {
        // 1. Packaged .app bundle: Contents/Resources/Assets/<name>.png
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Assets"),
           let img = NSImage(contentsOf: url) {
            return img
        }

        // 2. Packaged .app bundle with copied SwiftPM resource bundle
        if let resourceURL = Bundle.main.resourceURL {
            let candidates = [
                resourceURL.appendingPathComponent("MacZip_MacZipApp.bundle/Contents/Resources/Resources/Assets/\(name).png"),
                resourceURL.appendingPathComponent("MacZip_MacZipApp.bundle/Contents/Resources/Assets/\(name).png"),
                resourceURL.appendingPathComponent("Resources/Assets/\(name).png")
            ]
            for candidate in candidates where FileManager.default.fileExists(atPath: candidate.path) {
                if let img = NSImage(contentsOf: candidate) {
                    return img
                }
            }
        }

        // 3. SwiftPM debug/run fallback (never call Bundle.module inside a standalone .app bundle)
        if !Bundle.main.bundlePath.hasSuffix(".app") {
            let moduleCandidates = [
                Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Resources/Assets"),
                Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Assets")
            ]
            for candidate in moduleCandidates.compactMap({ $0 }) {
                if let img = NSImage(contentsOf: candidate) {
                    return img
                }
            }
        }

        return nil
    }
}
