// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BrowserProfileSplitter",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SplitterCore", targets: ["SplitterCore"]),
        .executable(name: "Launcher", targets: ["Launcher"]),
        .executable(name: "LinkRouter", targets: ["LinkRouter"]),
        .executable(name: "psplit", targets: ["psplit"]),
        .executable(name: "SplitterApp", targets: ["SplitterApp"]),
    ],
    targets: [
        .target(name: "SplitterCore"),
        .executableTarget(name: "Launcher", dependencies: ["SplitterCore"]),
        .executableTarget(name: "LinkRouter", dependencies: ["SplitterCore"]),
        .executableTarget(name: "psplit", dependencies: ["SplitterCore"]),
        .executableTarget(name: "SplitterApp", dependencies: ["SplitterCore"]),
        .target(name: "SplitterTestSupport", dependencies: ["SplitterCore"], path: "tests/Support"),
        .testTarget(name: "SplitterCoreTests", dependencies: ["SplitterCore", "SplitterTestSupport"],
                    path: "tests/SplitterCoreTests"),
        .testTarget(name: "LinkRouterTests", dependencies: ["LinkRouter", "SplitterCore", "SplitterTestSupport"],
                    path: "tests/LinkRouterTests"),
        .testTarget(name: "psplitTests", dependencies: ["psplit", "SplitterCore", "SplitterTestSupport"],
                    path: "tests/psplitTests"),
        .testTarget(name: "SplitterAppTests", dependencies: ["SplitterApp", "SplitterCore", "SplitterTestSupport"],
                    path: "tests/SplitterAppTests"),
    ]
)
