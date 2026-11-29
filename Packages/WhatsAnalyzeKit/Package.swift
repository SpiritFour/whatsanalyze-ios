// swift-tools-version: 6.0
import PackageDescription

/// Reading exports, the saved-chat library and the paywall rules, with no UI and no Apple-only
/// frameworks: it builds and tests on Linux too, so the parser can be checked
/// against the web app's fixtures without a Mac. The analysis, Wrapped and PDF
/// themselves run as the web app's own code in the app's web views.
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
            dependencies: [.product(name: "ZIPFoundation", package: "ZIPFoundation")]
        ),
        .testTarget(
            name: "ChatKitTests",
            dependencies: ["ChatKit"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
