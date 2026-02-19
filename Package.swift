// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "nano-clipboard",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "nano-clipboard", path: "Sources"),
    ]
)
