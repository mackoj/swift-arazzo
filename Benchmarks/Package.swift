// swift-tools-version: 6.4
import PackageDescription

let serialization = Context.environment["SWIFT_SERIALIZATION"] == "1"
let upstream = Context.environment["ARAZZO_UPSTREAM_SERIALIZATION"] == "1"
if upstream && !serialization {
    fatalError("ARAZZO_UPSTREAM_SERIALIZATION=1 requires SWIFT_SERIALIZATION=1.")
}

// swift-arazzo's benchmarks, on ordo-one/package-benchmark (https://www.swift.org/blog/benchmarks/). A separate
// package so the benchmark dependency stays out of ArazzoKit's dependency budget. Run from the repository root:
// `swift package --package-path Benchmarks benchmark`.
let package = Package(
    name: "Benchmarks",
    platforms: [.macOS(serialization ? "27" : "26")],
    dependencies: [
        .package(name: "swift-arazzo", path: "..", traits: serialization ? ["YAML", "Serialization"] : ["YAML"]),
        // For the compiled-JSONPath benchmark, the floor a `jsonpath` criterion could reach.
        serialization
            ? .package(
                url: "https://github.com/mackoj/swift-jsonpath.git", branch: "feature/swift-serialization-trait",
                traits: ["Serialization"])
            : .package(url: "https://github.com/mackoj/swift-jsonpath.git", from: "1.0.0"),
        .package(url: "https://github.com/ordo-one/package-benchmark.git", from: "1.47.1"),
    ]
        + (upstream
            ? [
                .package(
                    url: "https://github.com/mackoj/swift-yaml.git", branch: "feature/swift-serialization-trait",
                    traits: ["Serialization"]),
                .package(url: "https://github.com/swiftlang/swift-serialization.git", .upToNextMinor(from: "0.1.0")),
            ] : []),
    targets: [
        .executableTarget(
            name: "ArazzoBenchmarks",
            dependencies: [
                .product(name: "Benchmark", package: "package-benchmark"),
                .product(name: "ArazzoKit", package: "swift-arazzo"),
                .product(name: "ArazzoKitYAML", package: "swift-arazzo"),
                .product(name: "ArazzoKitSerialization", package: "swift-arazzo"),
                .product(name: "JSONPath", package: "swift-jsonpath"),
            ] + (upstream ? ["UpstreamCodecs"] : []),
            path: "Benchmarks/ArazzoBenchmarks",
            swiftSettings: strictSettings + (serialization ? [.define("ARAZZO_SERIALIZATION")] : [])
                + (upstream ? [.define("ARAZZO_UPSTREAM_SERIALIZATION")] : []),
            plugins: [
                .plugin(name: "BenchmarkPlugin", package: "package-benchmark")
            ]
        ),
        // Reads two `benchmark --format markdown` outputs and prints each benchmark's p50 before and after.
        .executableTarget(name: "p50", path: "Tools/P50", swiftSettings: strictSettings),
        // Reads an exported Time Profiler table and prints the hottest functions (scripts/profile.sh).
        .executableTarget(name: "hotspots", path: "Tools/Hotspots", swiftSettings: strictSettings),
    ]
        + (upstream
            ? [
                .target(
                    name: "UpstreamCodecs",
                    dependencies: [
                        .product(name: "ArazzoKit", package: "swift-arazzo"),
                        .product(name: "JSONPathSerialization", package: "swift-jsonpath"),
                        .product(name: "YAMLSerialization", package: "swift-yaml"),
                        .product(name: "YAML", package: "swift-yaml"),
                        .product(name: "SerializationJSON", package: "swift-serialization"),
                    ],
                    path: "Sources/UpstreamCodecs",
                    swiftSettings: strictSettings
                ),
                .testTarget(
                    name: "UpstreamIntegrationTests",
                    dependencies: [
                        "UpstreamCodecs",
                        .product(name: "ArazzoKit", package: "swift-arazzo"),
                        .product(name: "ArazzoKitYAML", package: "swift-arazzo"),
                    ],
                    swiftSettings: strictSettings
                ),
            ] : []),
    swiftLanguageModes: [.v6]
)

// The library's settings (see the root `Package.swift`): strict memory safety (SE-0458), the `ExistentialAny`,
// `InternalImportsByDefault` and `MemberImportVisibility` upcoming features, and warnings as errors (SE-0480).
var strictSettings: [SwiftSetting] {
    [
        .strictMemorySafety(),
        .enableUpcomingFeature("ExistentialAny"),
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("MemberImportVisibility"),
        .treatAllWarnings(as: .error),
    ]
}
