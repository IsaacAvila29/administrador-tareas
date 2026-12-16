// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaskManager",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "TaskManagerCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "TaskManager",
            dependencies: ["TaskManagerCore"]
        ),
        .testTarget(
            name: "TaskManagerCoreTests",
            dependencies: ["TaskManagerCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
