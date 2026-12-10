// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OpenSketcherCore",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "OpenSketcherCore", targets: ["OpenSketcherCore"]),
    ],
    dependencies: [
        .package(path: "../SketcherKit"),
    ],
    targets: [
        .target(
            name: "OpenSketcherCore",
            dependencies: ["SketcherKit"],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "OpenSketcherCoreTests",
            dependencies: ["OpenSketcherCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
