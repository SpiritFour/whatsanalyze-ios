// swift-tools-version: 6.2
import PackageDescription

/// The on-device AI reading: the web's pipeline (`utils/ai/onDevice/`,
/// bundled into Resources/onDevice.js by js/bundle.sh) run in JavaScriptCore,
/// with its two model tasks answered by any FoundationModels `LanguageModel`
/// as `@Generable` types. Apple platforms only (JavaScriptCore,
/// FoundationModels 27), so it's apart from WhatsAnalyzeKit, which CI also
/// tests on Linux.
let package = Package(
    name: "OnDeviceReading",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "OnDeviceReading", targets: ["OnDeviceReading"]),
    ],
    targets: [
        .target(
            name: "OnDeviceReading",
            resources: [.copy("Resources/onDevice.js"), .copy("Resources/ONDEVICE_VERSION")]
        ),
        .testTarget(name: "OnDeviceReadingTests", dependencies: ["OnDeviceReading"]),
    ]
)
