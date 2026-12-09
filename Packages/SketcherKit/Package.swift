// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "SketcherKit",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "SketcherKit", targets: ["SketcherKit"]),
    ],
    targets: [
        .target(name: "SketcherKit"),
        .testTarget(name: "SketcherKitTests", dependencies: ["SketcherKit"]),
    ]
)
