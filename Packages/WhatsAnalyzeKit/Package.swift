// swift-tools-version: 6.0
import PackageDescription

/// Everything that turns an export into numbers, with no UI and no Apple-only
/// frameworks: it builds and tests on Linux too, so the port of the web app's
/// logic can be checked against the web app's fixtures without a Mac.
let package = Package(
    name: "WhatsAnalyzeKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "ChatKit", targets: ["ChatKit"]),
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.19"),
    ],
    targets: [
        .target(
            name: "ChatKit",
            dependencies: [.product(name: "ZIPFoundation", package: "ZIPFoundation")],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "ChatKitTests",
            dependencies: ["ChatKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
