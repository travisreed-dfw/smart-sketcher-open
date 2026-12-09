// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "OpenSketcherUI",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "OpenSketcherUI", targets: ["OpenSketcherUI"]),
    ],
    dependencies: [
        .package(path: "../SketcherKit"),
        .package(path: "../OpenSketcherCore"),
    ],
    targets: [
        .target(
            name: "OpenSketcherUI",
            dependencies: ["SketcherKit", "OpenSketcherCore"]
        ),
        .testTarget(
            name: "OpenSketcherUITests",
            dependencies: ["OpenSketcherUI"]
        ),
    ]
)
