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
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "SplitterCore"),
        .executableTarget(name: "Launcher", dependencies: ["SplitterCore"]),
        .executableTarget(name: "LinkRouter", dependencies: ["SplitterCore"]),
        .executableTarget(name: "psplit", dependencies: ["SplitterCore"]),
        .executableTarget(
            name: "SplitterApp",
            dependencies: ["SplitterCore", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@loader_path/../Frameworks"])]
        ),
        .executableTarget(name: "AppWalkthrough"),
        .target(name: "SplitterTestSupport", dependencies: ["SplitterCore"], path: "Tests/Support"),
        .testTarget(name: "SplitterCoreTests", dependencies: ["SplitterCore", "SplitterTestSupport"]),
        .testTarget(name: "LinkRouterTests", dependencies: ["LinkRouter", "SplitterCore", "SplitterTestSupport"]),
        .testTarget(name: "psplitTests", dependencies: ["psplit", "SplitterCore", "SplitterTestSupport"]),
        .testTarget(name: "RepositoryRulesTests"),
        .testTarget(name: "SplitterAppTests", dependencies: ["SplitterApp", "SplitterCore", "SplitterTestSupport"]),
    ]
)
