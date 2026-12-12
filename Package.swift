// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "mdbk",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.4.0"),
    ],
    targets: [
        .executableTarget(
            name: "mdbk",
            dependencies: [.product(name: "Markdown", package: "swift-markdown")],
            path: "Sources/mdbk"
        ),
        .testTarget(name: "mdbkTests", dependencies: ["mdbk"], path: "Tests/mdbkTests"),
    ]
)
