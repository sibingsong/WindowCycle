// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "WindowCycle",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CycleCore"),
        .executableTarget(name: "WindowCycle", dependencies: ["CycleCore"]),
        .testTarget(name: "CycleCoreTests", dependencies: ["CycleCore"])
    ]
)
