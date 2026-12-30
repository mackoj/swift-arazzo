import ArazzoKit
import ArazzoKitBuilder
import ArazzoKitYAML
import Foundation
import Testing
#if Serialization
import ArazzoKitSerialization
#endif

/// Keeps the README snippets compiling and truthful.
@Suite("README examples")
struct ReadmeTests {
    #if Serialization
    @Test func swiftSerialization() throws {
        let document = Arazzo.Document(
            info: .init(title: "Example", version: "1"), sourceDescriptions: [], workflows: [])
        let bytes = try ArazzoSerialization.encode(document)
        let decoded = try ArazzoSerialization.decode(bytes, options: .init(strict: true))
        #expect(decoded == document)
    }
    #endif

    /// The landing page repeats README snippets in its code tour and install section (`data-readme` blocks); every
    /// line of them must be a README line, so this suite's checks of the README cover the page too.
    @Test func sitePagesQuoteTheReadme() throws {
        // Given the README and the landing page
        let root = Fixtures.directory.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let readme = try String(contentsOf: root.appendingPathComponent("README.md"), encoding: .utf8)
        let page = try String(contentsOf: root.appendingPathComponent("site/index.html"), encoding: .utf8)

        // When the page's README blocks are read back as text
        let blocks = page.components(separatedBy: " data-readme>").dropFirst().map { block in
            String(block.prefix { $0 != "<" })
                .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&amp;", with: "&")
        }
        let readmeLines = Set(readme.split(separator: "\n", omittingEmptySubsequences: false).map(String.init))
        let strayLines = blocks.flatMap { $0.split(separator: "\n").map(String.init) }.filter {
            !readmeLines.contains($0)
        }

        // Then there are blocks, and each of their lines is in the README
        #expect(blocks.count == 7)
        #expect(strayLines == [])
    }

    @Test func navigating() throws {
        let document = try Fixtures.document("pet-purchase-spec-example-1.1.arazzo.yaml")
        let workflow = try #require(document.workflow(id: "loginUserAndRetrievePet"))
        let step = try #require(workflow.step(id: "getPetStep"))

        var seen = ""
        switch step.target {
        case .operationId(let id): seen = "calls \(id)"
        case .operationPath(let path): seen = "calls \(path)"
        case .channelPath(let path): seen = "async channel \(path)"
        case .workflowId(let id): seen = "runs workflow \(id)"
        }
        #expect(seen.hasPrefix("calls {$sourceDescriptions"))

        guard case .path(let source, let pointer, _)? = step.target.operationReference else {
            Issue.record("expected an operation path")
            return
        }
        #expect(source == "petstoreDescription")
        #expect(pointer?.tokens == ["paths", "/pet/findByStatus", "get"])

        var names: [String] = []
        for case .inline(let parameter) in step.parameters { names.append(parameter.name) }
        #expect(names == ["status", "Authorization"])
    }

    @Test func buildingWithTheResultBuilder() throws {
        let document = Arazzo.Document {
            Info(title: "Pets", version: "1.0.0")
            Source("petstore", url: "https://example.com/openapi.yaml", type: .openapi)

            Workflow("adopt") {
                Input("petId", schema: ["type": "integer"], required: true)
                Step("getPet", operationId: "getPetById") {
                    Parameter("petId", in: .path, value: "$inputs.petId")
                    SuccessCriterion("$statusCode == 200")
                    OnFailure.retry("retry", after: 2, limit: 3)
                    Output("name", "$response.body#/name")
                }
                Output("adoptedName", "$steps.getPet.outputs.name")
            }
        }
        #expect(document.validate().errors.isEmpty)

        struct Endpoint {
            let id, operationId, summary: String
            let isFlaky: Bool
        }
        let endpoints = [
            Endpoint(id: "list", operationId: "listPets", summary: "List pets", isFlaky: false),
            Endpoint(id: "get", operationId: "getPet", summary: "Get a pet", isFlaky: true),
        ]
        let smoke = Arazzo.Document {
            Info(title: "Smoke tests", version: "1.0.0")
            Source("petstore", url: "https://example.com/openapi.yaml", type: .openapi)

            Workflow("smoke") {
                for endpoint in endpoints {
                    Step(endpoint.id, operationId: endpoint.operationId) {
                        SuccessCriterion("$statusCode == 200")
                        if endpoint.isFlaky {
                            OnFailure.retry("retry", after: 1, limit: 3)
                        }
                    }
                    .description(endpoint.summary)
                }
            }

            Components {
                Parameter("page", in: .query, value: 1)  // components.parameters.page
                FailureAction.retry("backoff", after: 5, limit: 10)  // components.failureActions.backoff
            }
        }
        #expect(smoke.workflows[0].steps.map(\.onFailure.count) == [0, 1])
        #expect(Array(smoke.components.parameters.keys) == ["page"])
        #expect(smoke.validate().errors.isEmpty)
    }

    @Test func buildingWithModelTypesAndHandles() throws {
        let workflow = Arazzo.Workflow("adopt", summary: "Adopt a pet") {
            Arazzo.Step("getPet", target: .operationId("getPetById"), timeout: 5_000) {
                Arazzo.Parameter(name: "petId", in: .path, value: "$inputs.petId")
                Arazzo.Criterion.simple("$statusCode == 200")
            }
        }
        #expect(workflow.steps.first?.parameters.count == 1)

        let adopt = Arazzo.Document {
            Workflow("adopt") {
                let petId = Input("petId", schema: ["type": "integer"], required: true)
                petId
                let getPet = Step("getPet", operationId: "getPetById") {
                    Parameter("petId", in: .path, value: petId.expression)  // $inputs.petId
                    Output("name", "$response.body#/name")
                }
                getPet
                Output("adoptedName", getPet.output("name"))  // $steps.getPet.outputs.name
            }
        }
        #expect(adopt.workflows[0].outputs["adoptedName"]?.runtimeExpression.rawValue == "$steps.getPet.outputs.name")
    }

    @Test func tellingEvaluationOutcomesApart() throws {
        let criterion = Arazzo.Criterion.simple("$statusCode == 200")
        var reported = ""
        do {
            _ = try criterion.evaluate(in: Arazzo.EvaluationContext())
        } catch .missingData(let expression) {
            reported = "\(expression) has no value yet"
        } catch {
            reported = "\(error)"
        }
        #expect(reported == "$statusCode has no value yet")
    }

    @Test func reportingAndFixingABrokenReference() throws {
        let yaml = try Fixtures.text("adopt-pet.arazzo.yaml")
        let typo = yaml.replacing("$steps.findPet.outputs.petId", with: "$steps.findPets.outputs.petId")
        let issues = try Arazzo.Document(yaml: typo).validate()
        #expect(issues.map(\.path) == ["/workflows/0/steps/1/parameters/0/value"])
        #expect(
            issues.map(\.message) == [
                "'$steps.findPets.outputs.petId' references unknown step 'findPets' in workflow 'adoptPet'."
            ])
        #expect(try Arazzo.Document(yaml: yaml).validate().isEmpty)
    }

    @Test func expressionsAndEvaluation() throws {
        let expression = try Arazzo.RuntimeExpression("$steps.login.outputs.token#/access")
        #expect(
            expression.kind == .steps(stepId: "login", outputName: "token", pointer: JSONPointer(tokens: ["access"])))

        var context = Arazzo.EvaluationContext()
        context.statusCode = 200
        context.response = .init(headers: ["Content-Type": "application/json"], body: ["pets": [["id": 1]]])
        context.stepOutputs = ["login": ["token": "abc"]]
        context.inputs = ["host": "api.example.com"]

        #expect(try Arazzo.Condition("$statusCode == 200 && $response.body#/pets/0/id == 1").evaluate(in: context))

        let template = Arazzo.ExpressionTemplate("https://{$inputs.host}/pets/{$steps.login.outputs.token}")
        #expect(template.render { context.resolve($0) } == "https://api.example.com/pets/abc")
        #expect(
            template.locatedSegments.map { template.rawValue[$0.range] } == [
                "https://", "{$inputs.host}", "/pets/", "{$steps.login.outputs.token}",
            ])

        let error = try #require(Arazzo.RuntimeExpression(lenient: "$steps.login.token").parseError)
        #expect(error.expression[error.range] == ".token")
    }

    @Test func jsonPathOnItsOwn() throws {
        let json =
            #"{"store": {"book": [{"title": "Sayings of the Century", "author": "Nigel Rees", "price": 8.95}, {"title": "Sword of Honour", "price": 12.99}, {"title": "Moby Dick", "price": 8.99}], "bicycle": {"price": 19.95}}}"#
        let document = try JSONValue(parsing: json)
        let path = try JSONPath("$.store.book[?@.price < 10].title")
        #expect(try path.values(in: document) == ["Sayings of the Century", "Moby Dick"])
        #expect(try path.paths(in: document).first?.description == "$['store']['book'][0]['title']")

        let jayway = try JSONPath("$.store.book[?(@.author =~ /.*REES/i)].price", dialect: .jayway)
        #expect(try jayway.values(in: document) == [.number(8.95)])
        let count = try JSONPath("$.store.book.length()", dialect: .jayway)
        #expect(try count.values(in: document) == [3])

        var mutable = document
        try mutable.replace(JSONPath("$..price"), with: 0)
        try mutable.remove(JSONPath("$.store.bicycle"))
        try mutable.map(JSONPath("$..title")) { .string($0.stringValue!.uppercased()) }
        try mutable.set("new", at: JSONPointer("/store/book/0/tag"))
        #expect(
            mutable["store"]?["book"]?[0] == [
                "title": "SAYINGS OF THE CENTURY", "author": "Nigel Rees", "price": 0, "tag": "new",
            ])
        #expect(mutable["store"]?["bicycle"] == nil)
    }

    @Test func jsonPathCriterion() throws {
        var context = Arazzo.EvaluationContext()
        context.response = .init(body: ["pets": [["status": "available"]]])
        context.inputs = ["status": "available"]
        let criterion = Arazzo.Criterion(
            context: try .init("$response.body"), condition: "$.pets[?@.status == '{$inputs.status}']", type: .jsonPath)
        #expect(criterion.isSatisfied(in: context))
    }
}
