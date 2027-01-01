// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "swift-arazzo",
    platforms: [
        // The minimums of swift-jsonpath and swift-yaml.
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
        .visionOS(.v1),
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
        .package(url: "https://github.com/mackoj/swift-jsonpath.git", from: "1.2.0"),
        .package(url: "https://github.com/mackoj/swift-yaml.git", from: "1.1.0"),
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
