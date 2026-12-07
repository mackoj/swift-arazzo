// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "swift-arazzo",
    platforms: [
        // swift-yaml (the `YAML` trait) uses `Span` and `InlineArray`, which ship in the OS 26 standard library.
        .macOS(.v26),
        .iOS(.v26),
        .tvOS(.v26),
        .watchOS(.v26),
        .visionOS(.v26),
    ],
    products: [
        // The core models, runtime expressions, condition evaluation and validation.
        // Depends only on swift-jsonpath; uses FoundationEssentials where available.
        .library(name: "ArazzoKit", targets: ["ArazzoKit"]),
        // YAML support (decoding/encoding) built on swift-yaml, when the `YAML` trait is enabled.
        .library(name: "ArazzoKitYAML", targets: ["ArazzoKitYAML"]),
        // A result-builder DSL that writes Arazzo documents. Depends only on ArazzoKit.
        .library(name: "ArazzoKitBuilder", targets: ["ArazzoKitBuilder"]),
    ],
    traits: [
        .trait(
            name: "YAML",
            description: "YAML decoding and encoding in ArazzoKitYAML, built on swift-yaml."
        ),
        .default(enabledTraits: ["YAML"]),
    ],
    dependencies: [
        .package(url: "https://github.com/mackoj/swift-jsonpath.git", from: "0.0.1"),
        .package(url: "https://github.com/mackoj/swift-yaml.git", from: "1.0.0-rc.1"),
    ],
    targets: [
        .target(
            name: "ArazzoKit",
            dependencies: [
                .product(name: "JSONPath", package: "swift-jsonpath")
            ],
            swiftSettings: strictSettings
        ),
        .target(
            name: "ArazzoKitYAML",
            dependencies: [
                "ArazzoKit",
                .product(name: "YAML", package: "swift-yaml", condition: .when(traits: ["YAML"])),
            ],
            swiftSettings: strictSettings
        ),
        .target(
            name: "ArazzoKitBuilder",
            dependencies: ["ArazzoKit"],
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "ArazzoKitTests",
            dependencies: [
                "ArazzoKit",
                "ArazzoKitYAML",
                "ArazzoKitBuilder",
            ],
            exclude: ["Fixtures"],
            swiftSettings: strictSettings
        ),
    ],
    swiftLanguageModes: [.v6]
)

var strictSettings: [SwiftSetting] {
    [
        .strictMemorySafety(),
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .treatAllWarnings(as: .error),
    ]
}
