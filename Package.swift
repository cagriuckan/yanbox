// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Yanbox",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "YanboxCore"),
        .executableTarget(name: "Yanbox", dependencies: ["YanboxCore"], resources: [.copy("Logos")]),
        .testTarget(name: "YanboxTests", dependencies: ["Yanbox"]),
        .testTarget(name: "YanboxCoreTests", dependencies: ["YanboxCore"]),
    ]
)
