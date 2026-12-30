// swift-tools-version: 6.4
import PackageDescription

let serialization = Context.environment["SWIFT_SERIALIZATION"] == "1"

let package = Package(
    name: "swift-arazzo",
    platforms: [
        // swift-yaml (the `YAML` trait) uses `Span` and `InlineArray`, which ship in the OS 26 standard library.
        .macOS(serialization ? "27" : "26"),
        .iOS(serialization ? "27" : "26"),
        .tvOS(serialization ? "27" : "26"),
        .watchOS(serialization ? "27" : "26"),
        .visionOS(serialization ? "27" : "26"),
    ],
    products: [
        // The core models, runtime expressions, condition evaluation and validation.
        // Depends only on swift-jsonpath; uses FoundationEssentials where available.
        .library(name: "ArazzoKit", targets: ["ArazzoKit"]),
        // YAML support (decoding/encoding) built on swift-yaml, when the `YAML` trait is enabled.
        .library(name: "ArazzoKitYAML", targets: ["ArazzoKitYAML"]),
        // A result-builder DSL that writes Arazzo documents. Depends only on ArazzoKit.
        .library(name: "ArazzoKitBuilder", targets: ["ArazzoKitBuilder"]),
        .library(name: "ArazzoKitSerialization", targets: ["ArazzoKitSerialization"]),
    ],
    traits: [
        .trait(
            name: "YAML",
            description: "YAML decoding and encoding in ArazzoKitYAML, built on swift-yaml."
        ),
        .trait(name: "Serialization", description: "Swift Serialization JSON integration."),
        .default(enabledTraits: ["YAML"]),
    ],
    dependencies: [
        serialization
            ? .package(
                url: "https://github.com/mackoj/swift-jsonpath.git", branch: "feature/swift-serialization-trait",
                traits: ["Serialization"])
            : .package(url: "https://github.com/mackoj/swift-jsonpath.git", from: "1.0.0"),
        serialization
            ? .package(
                url: "https://github.com/mackoj/swift-yaml.git", branch: "feature/swift-serialization-trait",
                traits: ["Serialization"])
            : .package(url: "https://github.com/mackoj/swift-yaml.git", from: "1.0.0"),
    ]
        + (serialization
            ? [.package(url: "https://github.com/swiftlang/swift-serialization.git", .upToNextMinor(from: "0.1.0"))]
            : []),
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
        .target(
            name: "ArazzoKitSerialization",
            dependencies: ["ArazzoKit"]
                + (serialization
                    ? [
                        .product(
                            name: "Serialization", package: "swift-serialization",
                            condition: .when(traits: ["Serialization"])),
                        .product(
                            name: "SerializationJSON", package: "swift-serialization",
                            condition: .when(traits: ["Serialization"])),
                    ] : []),
            swiftSettings: strictSettings
        ),
        .testTarget(
            name: "ArazzoKitTests",
            dependencies: [
                "ArazzoKit",
                "ArazzoKitYAML",
                "ArazzoKitBuilder",
                "ArazzoKitSerialization",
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
