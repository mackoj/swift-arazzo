// swift-tools-version: 6.4
import PackageDescription

// A package that depends on swift-arazzo the way an app does: as a dependency rather than the root package (so its
// default `YAML` trait, platform floors and manifest are resolved from the client's side), with no `@testable`,
// only the public API of its three products. It depends on the checkout around it; set `SWIFT_ARAZZO_VERSION` to a
// tag (for example `1.0.0-rc.1`) to test that release from GitHub instead.
let arazzo: Package.Dependency =
    if let version = Context.environment["SWIFT_ARAZZO_VERSION"] {
        .package(url: "https://github.com/mackoj/swift-arazzo", exact: Version(stringLiteral: version))
    } else {
        .package(name: "swift-arazzo", path: "..")
    }

let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v26)],
    dependencies: [arazzo],
    targets: [
        .testTarget(
            name: "ConsumerTests",
            dependencies: [
                .product(name: "ArazzoKit", package: "swift-arazzo"),
                .product(name: "ArazzoKitYAML", package: "swift-arazzo"),
                .product(name: "ArazzoKitBuilder", package: "swift-arazzo"),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        )
    ],
    swiftLanguageModes: [.v6]
)
