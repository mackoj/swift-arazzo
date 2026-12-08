import ArazzoKit
import ArazzoKitYAML
import Foundation
import Testing

/// The Arazzo 1.1 JSON Schema's own test suite (`tests/schema` in OAI/Arazzo-Specification, pinned in
/// `Fixtures/README.md`): documents the schema accepts (`pass`) and rejects (`fail`).
///
/// ArazzoKit agrees with the schema on each, except where the specification's prose, which the schema cannot express,
/// says more. Every such difference is listed here with its reason.
@Suite struct SchemaSuiteTests {
    struct Finding: Hashable, CustomStringConvertible {
        let rule: String
        let path: String
        var description: String { "\(rule) \(path)" }
    }

    /// Accepted by the schema, but an error under the specification's other rules.
    static let rejectedBeyondTheSchema: [String: Set<Finding>] = [
        // `channelPath` and `operationPath` MUST identify the source description with a runtime expression
        // (Step Object). The upstream `characterization-*` files exist to show the schema cannot check this.
        "async-with-channel-path.arazzo.yaml": [.init(rule: "step-targets", path: "/workflows/0/steps/0/channelPath")],
        "characterization-async-invalid-channelPath-string.arazzo.yaml": [
            .init(rule: "step-targets", path: "/workflows/0/steps/0/channelPath")
        ],
        "characterization-openapi-invalid-operationPath-string.arazzo.yaml": [
            .init(rule: "step-targets", path: "/workflows/0/steps/0/operationPath")
        ],
        // `$sourceDescriptions.userAPI#/paths/...` is not a runtime expression: the ABNF needs `.` after the name.
        "openapi-operation-path.arazzo.yaml": [.init(rule: "step-targets", path: "/workflows/0/steps/0/operationPath")],
        // The source description is named `UserAPI`, and names are case-sensitive.
        "openapi-success-criteria.arazzo.yaml": [.init(rule: "step-targets", path: "/workflows/0/steps/0/operationId")],
        "workflow-success-criteria.arazzo.yaml": [
            .init(rule: "step-targets", path: "/workflows/1/steps/0/operationId")
        ],
        // `$.status == 'accepted'` and `$.access_token != null` are not RFC 9535 JSONPath queries.
        "asyncapi-success-criteria.arazzo.yaml": [
            .init(rule: "criteria", path: "/workflows/0/steps/0/successCriteria/0/condition")
        ],
        "oauth-example.yaml": [
            .init(rule: "criteria", path: "/workflows/0/steps/1/successCriteria/1/condition"),
            .init(rule: "criteria", path: "/workflows/1/steps/0/successCriteria/1/condition"),
            .init(rule: "criteria", path: "/workflows/2/steps/0/successCriteria/1/condition"),
            .init(rule: "criteria", path: "/workflows/2/steps/1/successCriteria/1/condition"),
        ],
        // `$response.headers.Location`: the ABNF spells it `$response.header.Location`.
        "bnpl-example.yaml": [.init(rule: "runtime-expressions", path: "/workflows/0/steps/4/outputs/redirectUrl")],
    ]

    /// Rejected by the schema, but accepted here on purpose.
    static let acceptedDespiteTheSchema: Set<String> = [
        // The schema requires a step's `dependsOn` to have at least one entry. ArazzoKit reads `dependsOn: []` as no
        // dependencies, like an absent `dependsOn`, and writes it back that way.
        "async-depends-on-empty.arazzo.yaml"
    ]

    static func cases(_ group: String) -> [String] {
        let directory = Fixtures.directory.appendingPathComponent("schema-tests/\(group)")
        return ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted()
    }

    static func errors(in name: String, _ group: String) throws -> Set<Finding> {
        let text = try Fixtures.text("schema-tests/\(group)/\(name)")
        let issues = try Arazzo.Document(yaml: text).validate()
        return Set(issues.filter { $0.severity == .error }.map { Finding(rule: $0.rule, path: $0.path) })
    }

    @Test func theWholeSuiteIsHere() {
        #expect(Self.cases("pass").count == 44)
        #expect(Self.cases("fail").count == 30)
    }

    @Test("Documents the schema accepts", arguments: cases("pass"))
    func accepted(_ name: String) throws {
        #expect(try Self.errors(in: name, "pass") == Self.rejectedBeyondTheSchema[name] ?? [])
    }

    @Test("Documents the schema rejects", arguments: cases("fail"))
    func rejected(_ name: String) throws {
        let text = try Fixtures.text("schema-tests/fail/\(name)")
        guard let document = try? Arazzo.Document(yaml: text) else { return }  // rejected while decoding
        let errors = document.validate().filter { $0.severity == .error }
        if Self.acceptedDespiteTheSchema.contains(name) {
            #expect(errors.isEmpty)
        } else {
            #expect(!errors.isEmpty, "No error for \(name)")
        }
    }
}
