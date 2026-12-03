// swift-tools-version: 6.0
//
// Builds the EyeBreak app with only the Xcode Command Line Tools
// (no full Xcode). Use scripts/build-app.sh to turn the executable into
// EyeBreak.app. The Xcode project (EyeBreak.xcodeproj) builds the same sources.
import PackageDescription

let package = Package(
    name: "EyeBreak",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "EyeBreak", targets: ["EyeBreak"]),
    ],
    dependencies: [
        .package(path: "EyeBreakCore"),
    ],
    targets: [
        .executableTarget(
            name: "EyeBreak",
            dependencies: [.product(name: "EyeBreakCore", package: "EyeBreakCore")],
            path: "EyeBreak",
            // Xcode-only files (the asset catalog needs Xcode's actool).
            exclude: ["Assets.xcassets", "EyeBreak.entitlements"]
        ),
    ]
)
