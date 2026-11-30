// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacArchiver",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "MacArchiver", targets: ["MacArchiverApp"]),
        .library(name: "MacArchiverCore", targets: ["MacArchiverCore"])
    ],
    targets: [
        .target(
            name: "CPTYSpawn",
            path: "Sources/CPTYSpawn",
            publicHeadersPath: "include"
        ),
        .target(
            name: "MacArchiverCore",
            dependencies: ["CPTYSpawn"],
            path: "Sources/MacArchiverCore"
        ),
        .executableTarget(
            name: "MacArchiverApp",
            dependencies: ["MacArchiverCore"],
            path: "Sources/MacArchiverApp",
            resources: [
                .copy("Resources")
            ]
        ),
        .testTarget(
            name: "MacArchiverCoreTests",
            dependencies: ["MacArchiverCore"],
            path: "Tests/MacArchiverCoreTests"
        )
    ]
)
