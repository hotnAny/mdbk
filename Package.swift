// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "mdbk",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "mdbk", path: "Sources/mdbk"),
        .testTarget(name: "mdbkTests", dependencies: ["mdbk"], path: "Tests/mdbkTests"),
    ]
)
