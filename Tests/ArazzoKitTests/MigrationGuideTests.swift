import ArazzoKit
import ArazzoKitYAML
import Foundation
import Testing

/// The 1.0 side of each snippet in `docs/migrating-to-1.0.md`, so the guide keeps compiling. A changed snippet
/// changes its test.
@Suite struct MigrationGuideTests {
    @Test func typedParseErrors() {
        var message = ""
        do { _ = try Arazzo.RuntimeExpression("$nope") } catch { message = error.message }
        #expect(!message.isEmpty)
    }

    @Test func evaluationErrors() throws {
        var caught: Arazzo.EvaluationError?
        do {
            _ = try Arazzo.Criterion.simple("$statusCode == 200").evaluate(in: Arazzo.EvaluationContext())
        } catch .unsupported {
            caught = nil
        } catch .malformed {
            caught = nil
        } catch .missingData(let expression) {
            caught = .missingData(expression)
        }
        let statusCode = try Arazzo.RuntimeExpression("$statusCode")
        #expect(caught == .missingData(statusCode))
        #expect(try Arazzo.Condition("$statusCode == null").evaluate(in: Arazzo.EvaluationContext()))
    }

    @Test func aResolverReturnsNilForMissingData() throws {
        struct Values: Arazzo.RuntimeExpressionResolver {
            var values: [String: JSONValue]
            func resolve(_ expression: Arazzo.RuntimeExpression) -> JSONValue? {
                values[expression.rawValue]
            }
        }
        let resolver = Values(values: ["$statusCode": 200])
        #expect(try Arazzo.Criterion.simple("$statusCode == 200").evaluate(in: resolver))
        let template = Arazzo.ExpressionTemplate("status {$statusCode}")
        #expect(template.render { resolver.resolve($0) } == "status 200")
    }

    @Test func compilingAJSONPath() throws {
        let version = Arazzo.ExpressionType.Version.rfc9535
        let path = try JSONPath("$.pets[0]", dialect: version == .draftGoessnerDispatchJSONPath00 ? .jayway : .rfc9535)
        #expect(try path.values(in: ["pets": ["rex"]]) == ["rex"])
    }

    @Test func validation() throws {
        let rule = Arazzo.ValidationRule("workflow-summary") { document, report in
            for (index, workflow) in document.workflows.enumerated() where workflow.summary == nil {
                report.error("/workflows/\(index)", "Every workflow needs a summary.")
                report.warning("/workflows/\(index)", "Every workflow should have a summary.")
            }
        }
        let validator = Arazzo.Validator(rules: [rule])
        let issues = try Fixtures.document("adopt-pet.arazzo.yaml").validate(using: validator)
        #expect(issues.allSatisfy { $0.rule == "workflow-summary" })
        let issue = Arazzo.ValidationIssue(severity: .error, path: "/info", message: "m", rule: "r")
        #expect(issue.kind == .invalid && issue.workflowId == nil)
    }

    @Test func oneWayToDoEachThing() throws {
        let data = Data(try Fixtures.text("adopt-pet.arazzo.yaml").utf8)
        let document = try Arazzo.Document(jsonOrYAML: data)
        let parsed = try? Arazzo.RuntimeExpression("$statusCode")
        #expect(parsed != nil)
        #expect(Arazzo.Components() == Arazzo.Components())
        #expect(document.arazzo.isSupported)
        let value: JSONValue = ["a": 1]
        let text: String =
            switch value {
            case .string(let string): string
            default: value.jsonString
            }
        #expect(text == #"{"a":1}"#)
    }
}
