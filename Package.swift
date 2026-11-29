// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BrowserProfileSplitter",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SplitterCore", targets: ["SplitterCore"]),
        .executable(name: "Launcher", targets: ["Launcher"]),
    ],
    targets: [
        .target(name: "SplitterCore"),
        .executableTarget(name: "Launcher", dependencies: ["SplitterCore"]),
        .testTarget(name: "SplitterCoreTests", dependencies: ["SplitterCore"], path: "tests/SplitterCoreTests"),
    ]
)
