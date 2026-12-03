// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "EyeBreakCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "EyeBreakCore", targets: ["EyeBreakCore"]),
    ],
    targets: [
        .target(name: "EyeBreakCore"),
        .testTarget(name: "EyeBreakCoreTests", dependencies: ["EyeBreakCore"]),
    ]
)
