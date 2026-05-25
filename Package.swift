// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ya-ai-meter",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "YaAIMeterCore"),
        .executableTarget(
            name: "YaAIMeter",
            dependencies: ["YaAIMeterCore"]
        ),
        .testTarget(
            name: "YaAIMeterCoreTests",
            dependencies: ["YaAIMeterCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
