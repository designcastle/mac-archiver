// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacZip",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "MacZip", targets: ["MacZipApp"]),
        .library(name: "MacZipCore", targets: ["MacZipCore"])
    ],
    targets: [
        .target(
            name: "CPTYSpawn",
            path: "Sources/CPTYSpawn",
            publicHeadersPath: "include"
        ),
        .target(
            name: "MacZipCore",
            dependencies: ["CPTYSpawn"],
            path: "Sources/MacZipCore"
        ),
        .executableTarget(
            name: "MacZipApp",
            dependencies: ["MacZipCore"],
            path: "Sources/MacZipApp",
            resources: [
                .copy("Resources")
            ]
        ),
        .testTarget(
            name: "MacZipCoreTests",
            dependencies: ["MacZipCore"],
            path: "Tests/MacZipCoreTests"
        )
    ]
)
