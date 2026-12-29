// swift-tools-version: 6.2
import PackageDescription

/// Compares the models the on-device reading can use, on the same pipeline
/// and the same excerpts: Apple's on-device model, Private Cloud Compute and
/// Qwen3.5-2B (4-bit) through MLX Swift. See README.md.
///
/// Apart from OnDeviceReading so the app doesn't resolve MLX: `ReadingMLX`
/// is the third model, ready to link when the app gets a download screen.
/// MLX compiles Metal shaders, so build and test with xcodebuild (not
/// `swift test`), with Xcode's Metal toolchain installed.
let package = Package(
    name: "OnDeviceEval",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "ReadingMLX", targets: ["ReadingMLX"]),
    ],
    dependencies: [
        .package(path: "../OnDeviceReading"),
        .package(path: "../WhatsAnalyzeKit"),
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "3.33.0"),
        .package(url: "https://github.com/huggingface/swift-huggingface", from: "0.9.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0"),
    ],
    targets: [
        .target(
            name: "ReadingMLX",
            dependencies: [
                .product(name: "MLXFoundationModels", package: "mlx-swift-lm"),
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "HuggingFace", package: "swift-huggingface"),
                .product(name: "Tokenizers", package: "swift-transformers"),
            ]
        ),
        .testTarget(
            name: "ReadingEvaluations",
            dependencies: [
                "ReadingMLX",
                .product(name: "OnDeviceReading", package: "OnDeviceReading"),
                .product(name: "OnDeviceRuntime", package: "OnDeviceReading"),
                .product(name: "ChatKit", package: "WhatsAnalyzeKit"),
            ],
            resources: [.copy("Fixtures")]
        ),
    ]
)
