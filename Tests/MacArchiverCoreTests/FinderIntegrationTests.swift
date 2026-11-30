import Foundation
import Testing
@testable import MacArchiverCore

@Suite("MacArchiver FinderIntegrationManager Tests")
struct FinderIntegrationTests {
    @Test("Quick Actions install, plist lint, macarchiver:// URL parsing, and uninstall")
    func quickActionsLifecycle() throws {
        let fm = FileManager.default
        let tempServices = fm.temporaryDirectory
            .appendingPathComponent("MacArchiverServicesTest-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempServices) }

        let manager = FinderIntegrationManager(servicesDirectory: tempServices)
        #expect(!manager.areAllQuickActionsInstalled)

        try manager.installQuickActions(refreshServices: false)
        #expect(manager.areAllQuickActionsInstalled)
        let statuses = manager.installedStatuses()
        #expect(statuses.count == 3)
        #expect(statuses.allSatisfy { $0.isInstalled })

        for status in statuses {
            let infoPlist = status.workflowURL.appendingPathComponent("Contents/Info.plist")
            let docWflow = status.workflowURL.appendingPathComponent("Contents/document.wflow")
            for file in [infoPlist, docWflow] {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/plutil")
                proc.arguments = ["-lint", file.path]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe
                try proc.run()
                proc.waitUntilExit()
                #expect(proc.terminationStatus == 0)
            }
        }

        let payloadFile = URL(fileURLWithPath: "/tmp/macarchiver-finder-test-\(UUID().uuidString).json")
        let payload = FinderActionPayload(
            action: .compressEncrypt,
            paths: ["/tmp/folder with spaces/file 1.txt", "/tmp/another.tar.zst"]
        )
        let encoded = try JSONEncoder().encode(payload)
        try encoded.write(to: payloadFile)

        var comps = URLComponents(string: "macarchiver://action")!
        comps.queryItems = [URLQueryItem(name: "payload", value: payloadFile.path)]
        let parsed = FinderIntegrationManager.parseActionURL(comps.url!)
        #expect(parsed == payload)
        #expect(!fm.fileExists(atPath: payloadFile.path))

        let directURL = URL(string: "macarchiver://extractHere?path=%2Ftmp%2Fdemo.7z")!
        let parsedDirect = FinderIntegrationManager.parseActionURL(directURL)
        #expect(parsedDirect == FinderActionPayload(action: .extractHere, paths: ["/tmp/demo.7z"]))

        try manager.uninstallQuickActions(refreshServices: false)
        #expect(!manager.areAllQuickActionsInstalled)
    }
}
