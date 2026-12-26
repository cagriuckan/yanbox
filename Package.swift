// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Yanbox",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "YanboxCore"),
        .executableTarget(name: "Yanbox", dependencies: ["YanboxCore"]),
        .testTarget(name: "YanboxCoreTests", dependencies: ["YanboxCore"]),
    ]
)
