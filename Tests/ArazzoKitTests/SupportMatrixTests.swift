import ArazzoKit
import ArazzoKitYAML
import Testing

/// One test per row of the README's "Support by specification version" table: each proves what the row says about
/// decoding, validating and evaluating, on `support-matrix-1.0.arazzo.yaml` (what Arazzo 1.0 and 1.1 share) or
/// `async-order-1.1.arazzo.yaml` (what 1.1 adds). Validation is shown by breaking one reference in the fixture's text.
@Suite("Support matrix")
struct SupportMatrixTests {
    static let shared = "support-matrix-1.0.arazzo.yaml"
    static let v11 = "async-order-1.1.arazzo.yaml"

    /// The fixture, decoded strictly, with `original` replaced by `replacement` in its text first.
    static func document(
        _ name: String = shared, replacing original: String? = nil, with replacement: String = ""
    ) throws -> Arazzo.Document {
        var text = try Fixtures.text(name)
        if let original {
            #expect(text.contains(original), "The fixture no longer contains '\(original)'.")
            text = text.replacing(original, with: replacement)
        }
        return try Arazzo.Document(yaml: text, options: .init(strict: true))
    }

    /// The exchange the shared fixture's `search` step expects.
    static let search = Arazzo.EvaluationContext(
        url: "https://example.com/pets?status=available",
        method: "GET",
        statusCode: 200,
        request: .init(query: ["status": "available"]),
        response: .init(
            headers: ["content-type": "application/json", "X-Rate-Limit": "10"],
            body: ["pets": [["id": 7, "status": "available", "notes": ["a/b~c": "escaped"]]]]))

    static func searchStep(in document: Arazzo.Document) throws -> Arazzo.Step {
        try #require(document.workflow(id: "findPet")?.steps.first)
    }

    @Test func bothFixturesDecodeAndValidateClean() throws {
        #expect(try Self.document().validate().isEmpty)
        #expect(try Self.document(Self.v11).validate().isEmpty)
    }

    // MARK: Runtime expressions

    @Test func urlMethodAndStatusCode() throws {
        let step = try Self.searchStep(in: try Self.document())
        let criteria = try #require(step.successCriteria)
        #expect(try criteria[0].evaluate(in: Self.search))  // $statusCode == 200 && $method == 'GET'
        #expect(try criteria[1].evaluate(in: Self.search))  // $url == '…'
        // Missing runtime data is reported, not compared as `null`.
        #expect(throws: Arazzo.EvaluationError.missingData(expression("$statusCode"))) {
            try criteria[0].evaluate(in: Arazzo.EvaluationContext())
        }
        // Validation checks their syntax only: the values exist only at run time.
        let misspelled = try Self.document(replacing: "$statusCode == 200 &&", with: "$statuscode == 200 &&")
        #expect(
            misspelled.validate().contains(
                rule: "criteria", path: "/workflows/0/steps/0/successCriteria/0/condition", severity: .error))
    }

    @Test func requestAndResponse() throws {
        let step = try Self.searchStep(in: try Self.document())
        let criteria = try #require(step.successCriteria)
        #expect(try criteria[2].evaluate(in: Self.search))  // $request.query.status
        #expect(try criteria[3].evaluate(in: Self.search))  // $response.header.X-Rate-Limit, any case
        #expect(try step.outputs["petId"]?.evaluate(in: Self.search) == 7)  // $response.body#/pets/0/id
        // `~1` and `~0` in a body pointer are `/` and `~` (RFC 6901).
        #expect(try step.outputs["note"]?.evaluate(in: Self.search) == "escaped")
        #expect(throws: Arazzo.EvaluationError.missingData(expression("$response.body#/pets/0/id"))) {
            try step.outputs["petId"]?.evaluate(in: Arazzo.EvaluationContext())
        }
    }

    @Test func message() throws {
        let document = try Self.document(Self.v11)
        let confirm = try #require(document.workflow(id: "placeAsyncOrder")?.steps.last)
        let context = Arazzo.EvaluationContext(
            message: .init(body: ["status": "confirmed", "orderId": "o-1"]))
        #expect(try #require(confirm.successCriteria).areSatisfied(in: context))
        #expect(try confirm.outputs["orderId"]?.evaluate(in: context) == "o-1")
        // Under 1.0 the async step that receives the message is reported, not the `$message` expression itself.
        let as10 = try Self.document(Self.v11, replacing: "arazzo: 1.1.0", with: "arazzo: 1.0.1")
        #expect(as10.validate().contains(rule: "async-steps", path: "/workflows/0/steps/2", severity: .warning))
    }

    @Test func selfURI() throws {
        let document = try Self.document(Self.v11)
        let context = Arazzo.EvaluationContext(document: document)
        #expect(context.resolve(expression("$self")) == "https://api.example.com/workflows/async-order.arazzo.yaml")
        let as10 = try Self.document(Self.v11, replacing: "arazzo: 1.1.0", with: "arazzo: 1.0.1")
        #expect(as10.validate().contains(rule: "self-uri", path: "/$self", severity: .warning))
    }

    @Test func inputs() throws {
        let document = try Self.document()
        let step = try Self.searchStep(in: document)
        let status = try document.components.resolve(step.parameters[0])
        #expect(try status.value.evaluate(in: Arazzo.EvaluationContext(inputs: ["status": "sold"])) == "sold")
        #expect(throws: Arazzo.EvaluationError.missingData(expression("$inputs.status"))) {
            try status.value.evaluate(in: Arazzo.EvaluationContext())
        }
        let undeclared = try Self.document(replacing: "value: $inputs.status", with: "value: $inputs.colour")
        #expect(
            undeclared.validate().contains(
                rule: "runtime-expressions", path: "/workflows/0/steps/0/parameters/0/value", severity: .warning))
    }

    @Test func outputs() throws {
        let document = try Self.document()
        let lookup = try #require(document.workflow(id: "adopt")?.steps.first)
        let context = Arazzo.EvaluationContext(outputs: ["petId": 7])
        #expect(try lookup.outputs["petId"]?.evaluate(in: context) == 7)
        // Partial: `$outputs.<name>` is not checked against the workflow's declared outputs.
        let undeclared = try Self.document(replacing: "petId: $outputs.petId", with: "petId: $outputs.nothing")
        #expect(undeclared.validate().isEmpty)
    }

    @Test func steps() throws {
        let document = try Self.document()
        let workflow = try #require(document.workflow(id: "findPet"))
        let context = Arazzo.EvaluationContext(stepOutputs: ["search": ["petId": 7]])
        #expect(try workflow.outputs["petId"]?.evaluate(in: context) == 7)
        let unknown = try Self.document(
            replacing: "petId: $steps.search.outputs.petId", with: "petId: $steps.serch.outputs.petId")
        #expect(
            unknown.validate().contains(
                rule: "runtime-expressions", path: "/workflows/0/outputs/petId", severity: .error)
        )
    }

    @Test func workflows() throws {
        let document = try Self.document()
        let reserve = try #require(document.workflow(id: "adopt")?.steps.last)
        let petId = try document.components.resolve(reserve.parameters[0])
        let context = Arazzo.EvaluationContext(workflowOutputs: ["findPet": ["petId": 7]])
        #expect(try petId.value.evaluate(in: context) == 7)
        let unknown = try Self.document(
            replacing: "$workflows.findPet.outputs.petId", with: "$workflows.findPets.outputs.petId")
        #expect(
            unknown.validate().contains(
                rule: "runtime-expressions", path: "/workflows/1/steps/1/parameters/0/value", severity: .error))
    }

    @Test func sourceDescriptions() throws {
        let document = try Self.document()
        let context = Arazzo.EvaluationContext(document: document)
        #expect(
            context.resolve(expression("$sourceDescriptions.petstore.url"))
                == "https://example.com/petstore.openapi.yaml")
        // Partial: an operation or workflow reference has no value, since resolving it needs the source document.
        #expect(context.resolve(expression("$sourceDescriptions.petstore.findPets")) == nil)
        let unknown = try Self.document(
            replacing: "operationId: $sourceDescriptions.petstore.findPets",
            with: "operationId: $sourceDescriptions.petshop.findPets")
        #expect(
            unknown.validate().contains(
                rule: "step-targets", path: "/workflows/0/steps/0/operationId", severity: .error))
    }

    @Test func components() throws {
        let document = try Self.document()
        let step = try Self.searchStep(in: document)
        // A Reusable Object resolves to the component it names.
        #expect(try document.components.resolve(step.parameters[1]).name == "limit")
        #expect(try document.components.resolve(step.onFailure[0]).kind == .retry(.init(retryAfter: 1, retryLimit: 3)))
        // `$components.…` evaluates to the component's JSON.
        let context = Arazzo.EvaluationContext(document: document)
        #expect(context.resolve(expression("$components.parameters.pageSize"))?["value"] == 10)
        // Workflow inputs written as `$ref` to `components.inputs` resolve to that schema.
        let adopt = try #require(document.workflow(id: "adopt"))
        #expect(try document.resolvedInputs(for: adopt)?.properties["requestId"] != nil)
        let dangling = try Self.document(
            replacing: "$ref: '#/components/inputs/adoption'", with: "$ref: '#/components/inputs/adopt'")
        #expect(dangling.validate().contains(rule: "inputs", path: "/workflows/1/inputs/$ref", severity: .error))
        let missing = try Self.document(
            replacing: "reference: $components.parameters.pageSize", with: "reference: $components.parameters.size")
        #expect(
            missing.validate().contains(
                rule: "parameters", path: "/workflows/0/steps/0/parameters/1/reference", severity: .error))
    }

    // MARK: Workflow and step references

    @Test func workflowAndStepReferences() throws {
        let document = try Self.document()
        let lookup = try #require(document.workflow(id: "adopt")?.steps.first)
        #expect(lookup.target == .workflowId("findPet"))
        #expect(document.workflow(id: "adopt")?.dependsOn == ["findPet"])
        // Steps run in an order that satisfies `dependsOn` and the `$steps` references between them.
        let order = try #require(document.workflow(id: "adopt")).executionOrder(components: document.components)
        #expect(order.map(\.stepId) == ["lookup", "reserve"])

        // 1.1 step `dependsOn`: honoured by `executionOrder` even against the declared order, and checked.
        var async = try Self.document(Self.v11)
        async.workflows[0].steps.swapAt(1, 2)  // confirmOrder, which depends on placeOrder, now comes first
        let asyncOrder = try async.workflows[0].executionOrder(components: async.components)
        #expect(asyncOrder.map(\.stepId) == ["findPets", "placeOrder", "confirmOrder"])
        let unknownStep = try Self.document(
            Self.v11, replacing: "dependsOn:\n          - placeOrder", with: "dependsOn:\n          - placeOrders")
        #expect(
            unknownStep.validate().contains(
                rule: "step-dependencies", path: "/workflows/0/steps/2/dependsOn/0", severity: .error))

        let target = try Self.document(
            replacing: "workflowId: findPet\n        parameters:", with: "workflowId: lost\n        parameters:")
        #expect(
            target.validate().contains(rule: "step-targets", path: "/workflows/1/steps/0/workflowId", severity: .error))

        let dependency = try Self.document(replacing: "dependsOn:\n      - findPet", with: "dependsOn:\n      - lost")
        #expect(
            dependency.validate().contains(
                rule: "workflow-dependencies", path: "/workflows/1/dependsOn/0", severity: .error))

        let gotoStep = try Self.document(
            replacing: "stepId: lookup\n          - name: startOver", with: "stepId: lost\n          - name: startOver")
        #expect(
            gotoStep.validate().contains(
                rule: "actions", path: "/workflows/1/steps/1/onFailure/0/stepId", severity: .error))

        let gotoWorkflow = try Self.document(
            replacing: "type: goto\n            workflowId: findPet", with: "type: goto\n            workflowId: lost")
        #expect(
            gotoWorkflow.validate().contains(
                rule: "actions", path: "/workflows/1/steps/1/onFailure/1/workflowId", severity: .error))
    }

    // MARK: Criteria

    @Test func simpleCriteria() throws {
        let criteria = try #require(try Self.searchStep(in: try Self.document()).successCriteria)
        #expect(criteria[0].effectiveType == .simple)
        #expect(try criteria[0].evaluate(in: Self.search))
        let broken = try Self.document(replacing: "$statusCode == 200 &&", with: "$statusCode === 200 &&")
        #expect(
            broken.validate().contains(
                rule: "criteria", path: "/workflows/0/steps/0/successCriteria/0/condition", severity: .error))
    }

    @Test func regexCriteria() throws {
        let criteria = try #require(try Self.searchStep(in: try Self.document()).successCriteria)
        #expect(criteria[4].effectiveType == .regex)
        #expect(try criteria[4].evaluate(in: Self.search))
        let broken = try Self.document(replacing: "condition: ^application/json", with: "condition: ^application/(json")
        #expect(
            broken.validate().contains(
                rule: "criteria", path: "/workflows/0/steps/0/successCriteria/4/condition", severity: .error))
    }

    @Test(
        "JSONPath criteria pass when they select at least one node",
        arguments: [("$.pets[?@.status == 'sold']", false), ("$.pets[0]", true), ("$.pets[*]", true)])
    func jsonPathCriteria(_ condition: String, _ passes: Bool) throws {
        let criteria = try #require(try Self.searchStep(in: try Self.document()).successCriteria)
        #expect(criteria[5].effectiveType == .jsonPath)
        #expect(try criteria[5].evaluate(in: Self.search))  // RFC 9535
        #expect(try criteria[6].evaluate(in: Self.search))  // draft-goessner-dispatch-jsonpath-00 (Jayway)
        var context = Self.search
        context.response?.body = ["pets": [["status": "available"], ["status": "pending"]]]
        let criterion = Arazzo.Criterion(
            context: expression("$response.body"), condition: condition, type: .jsonPath)
        #expect(try criterion.evaluate(in: context) == passes)
    }

    @Test func xPathCriteria() throws {
        let criteria = try #require(try Self.searchStep(in: try Self.document()).successCriteria)
        #expect(criteria[7].effectiveType == .xPath)
        // Decoded and validated like any criterion, but not evaluated without a QueryEvaluator that supports XPath.
        #expect(throws: Arazzo.EvaluationError.unsupported(.xPath)) {
            try criteria[7].evaluate(in: Self.search)
        }
        #expect(!criteria[7].isSatisfied(in: Self.search))

        struct XPath: Arazzo.QueryEvaluator {
            func supports(_ kind: Arazzo.ExpressionType.Kind, version: Arazzo.ExpressionType.Version) -> Bool {
                kind == .xPath
            }
            func evaluateCondition(
                _ condition: String, kind: Arazzo.ExpressionType.Kind, version: Arazzo.ExpressionType.Version,
                context: JSONValue
            ) throws -> Bool { true }
            func select(
                _ selector: String, kind: Arazzo.ExpressionType.Kind, version: Arazzo.ExpressionType.Version,
                context: JSONValue
            ) throws -> JSONValue? { nil }
        }
        #expect(try criteria[7].evaluate(in: Self.search, queryEvaluator: XPath()))
    }

    // MARK: Version differences

    @Test func arazzo11FeaturesAreReportedUnder10() throws {
        let issues = try Self.document(Self.v11, replacing: "arazzo: 1.1.0", with: "arazzo: 1.0.1").validate()
        #expect(issues.errors.isEmpty)
        #expect(issues.contains(rule: "self-uri", path: "/$self", severity: .warning))
        #expect(issues.contains(rule: "async-steps", path: "/workflows/0/steps/1", severity: .warning))
        #expect(issues.contains(rule: "parameters", path: "/workflows/0/steps/0/parameters/0/in", severity: .warning))
        #expect(
            issues.contains(rule: "criteria", path: "/workflows/0/steps/0/successCriteria/1/type", severity: .warning))
        #expect(issues.contains(rule: "selectors", path: "/workflows/0/steps/0/outputs/petId", severity: .warning))
        #expect(
            issues.contains(
                rule: "selectors", path: "/workflows/0/steps/1/requestBody/replacements/1/targetSelectorType",
                severity: .warning))
    }
}
