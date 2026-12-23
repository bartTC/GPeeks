// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "GPeeks",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "GPeeks", path: "Sources/GPeeks", exclude: ["AGENTS.md"]),
        .testTarget(name: "GPeeksTests", dependencies: ["GPeeks"], path: "Tests/GPeeksTests"),
    ]
)
