import Foundation

public enum FinderActionKind: String, Codable, Sendable {
    case compress
    case compressEncrypt
    case extract
    case extractHere
}

public struct FinderActionPayload: Codable, Sendable, Equatable {
    public let action: FinderActionKind
    public let paths: [String]

    public init(action: FinderActionKind, paths: [String]) {
        self.action = action
        self.paths = paths
    }
}

public struct QuickActionDefinition: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let workflowFileName: String
    public let action: FinderActionKind
    public let sendFileTypes: [String]
    public let description: String

    public init(
        id: String,
        title: String,
        workflowFileName: String,
        action: FinderActionKind,
        sendFileTypes: [String],
        description: String
    ) {
        self.id = id
        self.title = title
        self.workflowFileName = workflowFileName
        self.action = action
        self.sendFileTypes = sendFileTypes
        self.description = description
    }
}

public struct QuickActionStatus: Identifiable, Sendable {
    public let definition: QuickActionDefinition
    public let isInstalled: Bool
    public let workflowURL: URL

    public var id: String { definition.id }
}

public struct FinderIntegrationManager: Sendable {
    public static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    public static let pbsPath = "/System/Library/CoreServices/pbs"

    public static let extractableArchiveUTIs: [String] = [
        "public.zip-archive",
        "org.gnu.gnu-zip-archive",
        "org.gnu.gnu-zip-tar-archive",
        "public.tar-archive",
        "org.tukaani.xz-archive",
        "org.bzip.bzip2-archive",
        "org.7-zip.7-zip-archive",
        "com.rarlab.rar-archive",
        "public.archive"
    ]

    public static let definitions: [QuickActionDefinition] = [
        QuickActionDefinition(
            id: "compress",
            title: "Compress with MacArchiver",
            workflowFileName: "Compress with MacArchiver.workflow",
            action: .compress,
            sendFileTypes: ["public.item"],
            description: "Open the selected Finder items in MacArchiver ready to create an archive."
        ),
        QuickActionDefinition(
            id: "compressEncrypt",
            title: "Compress & Encrypt with MacArchiver",
            workflowFileName: "Compress & Encrypt with MacArchiver.workflow",
            action: .compressEncrypt,
            sendFileTypes: ["public.item"],
            description: "Open the selected Finder items in MacArchiver with AES-256 encryption enabled."
        ),
        QuickActionDefinition(
            id: "extractHere",
            title: "Extract Here with MacArchiver",
            workflowFileName: "Extract Here with MacArchiver.workflow",
            action: .extractHere,
            sendFileTypes: extractableArchiveUTIs,
            description: "Extract the selected archive (.zip, .tar.zst, .tar.gz, .7z, .rar, .aar, etc.) right next to the original."
        )
    ]

    public let servicesDirectory: URL

    public init(
        servicesDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Services", isDirectory: true)
    ) {
        self.servicesDirectory = servicesDirectory
    }

    public func installedStatuses() -> [QuickActionStatus] {
        let fm = FileManager.default
        return Self.definitions.map { def in
            let workflowURL = servicesDirectory.appendingPathComponent(def.workflowFileName, isDirectory: true)
            let wflowFile = workflowURL.appendingPathComponent("Contents/document.wflow")
            let infoFile = workflowURL.appendingPathComponent("Contents/Info.plist")
            let installed = fm.fileExists(atPath: wflowFile.path) && fm.fileExists(atPath: infoFile.path)
            return QuickActionStatus(definition: def, isInstalled: installed, workflowURL: workflowURL)
        }
    }

    public var areAllQuickActionsInstalled: Bool {
        installedStatuses().allSatisfy(\.isInstalled)
    }

    public func installQuickActions(refreshServices: Bool = true) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: servicesDirectory, withIntermediateDirectories: true)

        for def in Self.definitions {
            let workflowURL = servicesDirectory.appendingPathComponent(def.workflowFileName, isDirectory: true)
            let contentsURL = workflowURL.appendingPathComponent("Contents", isDirectory: true)
            try fm.createDirectory(at: contentsURL, withIntermediateDirectories: true)

            let infoPlist = Self.makeInfoPlist(for: def)
            let infoData = try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
            try infoData.write(to: contentsURL.appendingPathComponent("Info.plist"), options: .atomic)

            let documentWflow = Self.makeDocumentWflow(for: def)
            let wflowData = try PropertyListSerialization.data(fromPropertyList: documentWflow, format: .xml, options: 0)
            try wflowData.write(to: contentsURL.appendingPathComponent("document.wflow"), options: .atomic)
        }

        if refreshServices {
            Self.refreshServicesCacheSync()
        }
    }

    public func uninstallQuickActions(refreshServices: Bool = true) throws {
        let fm = FileManager.default
        for def in Self.definitions {
            let workflowURL = servicesDirectory.appendingPathComponent(def.workflowFileName, isDirectory: true)
            if fm.fileExists(atPath: workflowURL.path) {
                try fm.removeItem(at: workflowURL)
            }
        }
        if refreshServices {
            Self.refreshServicesCacheSync()
        }
    }

    public static func registerAppBundle(_ bundleURL: URL) async throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: lsregisterPath) {
            _ = try await PTYProcessRunner.runDirect(
                executablePath: lsregisterPath,
                arguments: ["-f", bundleURL.path]
            )
        }
        if fm.fileExists(atPath: pbsPath) {
            _ = try await PTYProcessRunner.runDirect(
                executablePath: pbsPath,
                arguments: ["-update"]
            )
        }
    }

    public static func refreshServicesCache() async {
        guard FileManager.default.fileExists(atPath: pbsPath) else { return }
        _ = try? await PTYProcessRunner.runDirect(executablePath: pbsPath, arguments: ["-update"])
    }

    private static func refreshServicesCacheSync() {
        guard FileManager.default.fileExists(atPath: pbsPath) else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pbsPath)
        proc.arguments = ["-update"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
    }

    public static func parseActionURL(_ url: URL) -> FinderActionPayload? {
        guard url.scheme?.lowercased() == "macarchiver" else { return nil }
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }

        let queryItems = components.queryItems ?? []

        if let payloadPath = queryItems.first(where: { $0.name == "payload" })?.value, !payloadPath.isEmpty {
            let payloadURL = URL(fileURLWithPath: payloadPath)
            defer {
                if payloadURL.path.hasPrefix("/tmp/macarchiver-finder-") || payloadURL.path.hasPrefix("/private/tmp/macarchiver-finder-") {
                    try? FileManager.default.removeItem(at: payloadURL)
                }
            }
            if let data = try? Data(contentsOf: payloadURL),
               let payload = try? JSONDecoder().decode(FinderActionPayload.self, from: data) {
                return payload
            }
        }

        let hostOrPath = (components.host ?? components.path).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let kind = FinderActionKind(rawValue: hostOrPath) {
            let paths = queryItems.filter { $0.name == "path" }.compactMap(\.value).filter { !$0.isEmpty }
            if !paths.isEmpty {
                return FinderActionPayload(action: kind, paths: paths)
            }
        }

        return nil
    }

    // MARK: - Automator Workflow Plist Builders

    private static func makeInfoPlist(for def: QuickActionDefinition) -> [String: Any] {
        [
            "NSServices": [
                [
                    "NSBackgroundColorName": "background",
                    "NSIconName": "NSActionTemplate",
                    "NSMenuItem": [
                        "default": def.title
                    ],
                    "NSMessage": "runWorkflowAsService",
                    "NSRequiredContext": [
                        "NSApplicationIdentifier": "com.apple.finder"
                    ],
                    "NSSendFileTypes": def.sendFileTypes
                ]
            ]
        ]
    }

    private static func makeDocumentWflow(for def: QuickActionDefinition) -> [String: Any] {
        let actionUUID = UUID().uuidString.uppercased()
        let inputUUID = UUID().uuidString.uppercased()
        let outputUUID = UUID().uuidString.uppercased()

        let script = """
        if [ "$#" -eq 0 ]; then exit 0; fi
        PAYLOAD_FILE=$(/usr/bin/mktemp /tmp/macarchiver-finder-XXXXXX.json)
        /usr/bin/python3 - "$PAYLOAD_FILE" "\(def.action.rawValue)" "$@" <<'PY'
        import json, sys
        out_path = sys.argv[1]
        action = sys.argv[2]
        paths = sys.argv[3:]
        with open(out_path, "w", encoding="utf-8") as f:
            json.dump({"action": action, "paths": paths}, f)
        PY
        /usr/bin/open "macarchiver://action?payload=$PAYLOAD_FILE"
        """

        return [
            "AMApplicationBuild": "523",
            "AMApplicationVersion": "2.10",
            "AMDocumentVersion": "2",
            "actions": [
                [
                    "action": [
                        "AMAccepts": [
                            "Container": "List",
                            "Optional": true,
                            "Types": ["com.apple.cocoa.string"]
                        ],
                        "AMActionVersion": "2.0.3",
                        "AMApplication": ["Automator"],
                        "AMParameterProperties": [
                            "COMMAND_STRING": [String: Any](),
                            "CheckedForUserDefaultShell": [String: Any](),
                            "inputMethod": [String: Any](),
                            "shell": [String: Any](),
                            "source": [String: Any]()
                        ],
                        "AMProvides": [
                            "Container": "List",
                            "Types": ["com.apple.cocoa.string"]
                        ],
                        "ActionBundlePath": "/System/Library/Automator/Run Shell Script.action",
                        "ActionName": "Run Shell Script",
                        "ActionParameters": [
                            "COMMAND_STRING": script,
                            "CheckedForUserDefaultShell": true,
                            "inputMethod": 1,
                            "shell": "/bin/zsh",
                            "source": ""
                        ],
                        "BundleIdentifier": "com.apple.RunShellScript",
                        "CFBundleVersion": "2.0.3",
                        "CanShowSelectedItemsWhenRun": false,
                        "CanShowWhenRun": false,
                        "Category": ["AMCategoryUtilities"],
                        "Class Name": "RunShellScriptAction",
                        "InputUUID": inputUUID,
                        "Keywords": ["Shell", "Script", "Command", "Run", "Unix"],
                        "OutputUUID": outputUUID,
                        "UUID": actionUUID,
                        "UnlocalizedApplications": ["Automator"],
                        "arguments": [
                            "0": ["default value": 0, "name": "inputMethod", "required": "0", "type": "0", "uuid": "0"],
                            "1": ["default value": "", "name": "source", "required": "0", "type": "0", "uuid": "1"],
                            "2": ["default value": false, "name": "CheckedForUserDefaultShell", "required": "0", "type": "0", "uuid": "2"],
                            "3": ["default value": "", "name": "COMMAND_STRING", "required": "0", "type": "0", "uuid": "3"],
                            "4": ["default value": "/bin/sh", "name": "shell", "required": "0", "type": "0", "uuid": "4"]
                        ],
                        "isViewVisible": 1,
                        "location": "309.000000:305.000000",
                        "nibPath": "/System/Library/Automator/Run Shell Script.action/Contents/Resources/Base.lproj/main.nib"
                    ],
                    "isViewVisible": 1
                ]
            ],
            "connectors": [String: Any](),
            "workflowMetaData": [
                "applicationBundleID": "com.apple.finder",
                "applicationBundleIDsByPath": [
                    "/System/Library/CoreServices/Finder.app": "com.apple.finder"
                ],
                "applicationPath": "/System/Library/CoreServices/Finder.app",
                "applicationPaths": ["/System/Library/CoreServices/Finder.app"],
                "inputTypeIdentifier": "com.apple.Automator.fileSystemObject",
                "outputTypeIdentifier": "com.apple.Automator.nothing",
                "presentationMode": 15,
                "processesInput": false,
                "serviceApplicationBundleID": "com.apple.finder",
                "serviceApplicationPath": "/System/Library/CoreServices/Finder.app",
                "serviceInputTypeIdentifier": "com.apple.Automator.fileSystemObject",
                "serviceOutputTypeIdentifier": "com.apple.Automator.nothing",
                "serviceProcessesInput": false,
                "systemImageName": "NSActionTemplate",
                "useAutomaticInputType": false,
                "workflowTypeIdentifier": "com.apple.Automator.servicesMenu"
            ]
        ]
    }
}
