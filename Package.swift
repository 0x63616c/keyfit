// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "KeyFitCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "KeyFitCore",
            targets: ["KeyFitCore"]
        )
    ],
    targets: [
        .target(
            name: "KeyFitCore",
            path: "Sources/KeyFitCore"
        ),
        .testTarget(
            name: "KeyFitCoreTests",
            dependencies: ["KeyFitCore"],
            path: "Tests/KeyFitCoreTests"
        )
    ]
)
