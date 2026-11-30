import AppKit
import Foundation

public enum AppAssets {
    public static func image(named name: String) -> NSImage? {
        if let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Assets"),
           let img = NSImage(contentsOf: url) {
            return img
        }

        if let resourceURL = Bundle.main.resourceURL {
            let candidates = [
                resourceURL.appendingPathComponent("MacArchiver_MacArchiverApp.bundle/Contents/Resources/Resources/Assets/\(name).png"),
                resourceURL.appendingPathComponent("MacArchiver_MacArchiverApp.bundle/Contents/Resources/Assets/\(name).png"),
                resourceURL.appendingPathComponent("Resources/Assets/\(name).png")
            ]
            for candidate in candidates where FileManager.default.fileExists(atPath: candidate.path) {
                if let img = NSImage(contentsOf: candidate) {
                    return img
                }
            }
        }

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
