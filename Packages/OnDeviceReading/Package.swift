// swift-tools-version: 6.2
import PackageDescription

/// The on-device AI reading. `OnDeviceReading` is what the app links: the two
/// model tasks of the web's pipeline (`utils/ai/onDevice/`), answered by any
/// FoundationModels `LanguageModel` as `@Generable` types. `OnDeviceRuntime`
/// runs the whole pipeline in JavaScriptCore (bundled into
/// Resources/onDevice.js by js/bundle.sh), for the tests and OnDeviceEval: the
/// app runs it in its web view. Apple platforms only (JavaScriptCore,
/// FoundationModels 27), so it's apart from WhatsAnalyzeKit, which CI also
/// tests on Linux.
let package = Package(
    name: "OnDeviceReading",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "OnDeviceReading", targets: ["OnDeviceReading"]),
        .library(name: "OnDeviceRuntime", targets: ["OnDeviceRuntime"]),
    ],
    targets: [
        .target(name: "OnDeviceReading"),
        .target(
            name: "OnDeviceRuntime",
            dependencies: ["OnDeviceReading"],
            resources: [.copy("Resources/onDevice.js"), .copy("Resources/ONDEVICE_VERSION")]
        ),
        .testTarget(name: "OnDeviceRuntimeTests", dependencies: ["OnDeviceReading", "OnDeviceRuntime"]),
    ]
)
