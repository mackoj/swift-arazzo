import LLMCheck
import SwiftSyntax

/// The detectors, separate from the codebase so `DetectorTests` can run them on snippets.
enum Detect {
    /// Types whose every use is I/O or shared global state.
    static let impureTypes: Set<String> = [
        "FileManager", "FileHandle", "URLSession", "ProcessInfo", "NotificationCenter", "UserDefaults", "Bundle",
        "DispatchQueue",
    ]

    /// Uses of I/O, a clock, randomness or a singleton: `FileManager.default`, `Date()`, `Date.now`, `UUID()`,
    /// `print(x)`. `Date(timeIntervalSince1970:)` and `UUID(uuidString:)` are pure and pass.
    static func impureCode(in scope: Scope) -> [Match<Syntax>] {
        let calls = scope.calls(named: "Date", "UUID", "print").filter { call in
            call.node.calledExpression.is(DeclReferenceExprSyntax.self)
                && (call.node.calledName == "print" || call.node.arguments.isEmpty)
        }
        let now = scope.containing("Date.now").nodes(of: MemberAccessExprSyntax.self) {
            $0.node.declName.baseName.text == "now" && $0.node.base?.trimmedDescription == "Date"
        }
        return scope.references(to: impureTypes) + calls.map(\.erased) + now.map(\.erased)
    }

    /// `import Foundation` anywhere but the `#else` of `#if canImport(FoundationEssentials)`.
    static func unguardedFoundationImports(in scope: Scope) -> [Match<ImportDeclSyntax>] {
        scope.imports(of: "Foundation").filter { match in
            guard let clause = match.node.enclosingIfConfigClauses.first else { return true }
            return !(clause.isElse && clause.ifCondition == "canImport(FoundationEssentials)")
        }
    }

    /// What `ArazzoKit` may import. Its only package dependency is swift-jsonpath.
    static let arazzoKitModules: Set<String> = ["JSONPath", "FoundationEssentials", "Foundation"]

    /// What `ArazzoKitBuilder` may import: it is a layer over `ArazzoKit`, which re-exports `JSONPath`.
    static let arazzoKitBuilderModules: Set<String> = ["ArazzoKit"]

    /// Imports in `ArazzoKit` or `ArazzoKitBuilder` outside their budget, and `import YAML` (swift-yaml) in `ArazzoKitYAML` outside
    /// `#if YAML`.
    static func importsOverBudget(
        arazzoKit: Scope, arazzoKitYAML: Scope, arazzoKitBuilder: Scope
    ) -> [Match<ImportDeclSyntax>] {
        let kit = arazzoKit.imports.filter { !arazzoKitModules.contains($0.node.moduleName) }
        let builder = arazzoKitBuilder.imports.filter { !arazzoKitBuilderModules.contains($0.node.moduleName) }
        let yaml = arazzoKitYAML.imports(of: "YAML").filter { match in
            !match.node.enclosingIfConfigClauses.contains {
                !$0.isElse && $0.condition?.trimmedDescription == "YAML"
            }
        }
        return kit + yaml + builder
    }

    /// Public structs and enums that are not declared `Hashable` and `Sendable`.
    static func publicTypesMissingConformances(in scope: Scope) -> [Declaration] {
        (scope.structs + scope.enums).withModifier("public").filter {
            !($0.inherits(from: "Hashable") && $0.inherits(from: "Sendable"))
        }
    }
}
