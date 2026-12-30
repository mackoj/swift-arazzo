import ArazzoKit
import ArazzoKitYAML
#if ARAZZO_SERIALIZATION
import ArazzoKitSerialization
#endif
import Benchmark
import Foundation
import JSONPath
#if ARAZZO_UPSTREAM_SERIALIZATION
import UpstreamCodecs
#endif

/// The published examples the test suite decodes, read from `Tests/ArazzoKitTests/Fixtures` so there is one copy.
enum Fixtures {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appendingPathComponent("Tests/ArazzoKitTests/Fixtures")

    static let names = [
        "ExtendedParametersExample.arazzo.yaml", "FAPI-PAR.arazzo.yaml", "LoginAndRetrievePets.arazzo.yaml",
        "bnpl-arazzo.yaml", "oauth.arazzo.yaml", "pet-coupons.arazzo.yaml",
        "pet-purchase-spec-example-1.1.arazzo.yaml", "async-order-1.1.arazzo.yaml",
    ]

    static let yaml: [String] = names.map {
        try! String(contentsOf: directory.appendingPathComponent($0), encoding: .utf8)
    }

    static let documents: [Arazzo.Document] = yaml.map { try! Arazzo.Document(yaml: $0) }

    /// The bnpl example with its workflows repeated `copies` times under new IDs: a description far larger than the
    /// published ones, to show costs that grow with size.
    static func large(copies: Int = 50) -> Arazzo.Document {
        large(from: try! Arazzo.Document(yaml: yaml[names.firstIndex(of: "bnpl-arazzo.yaml")!]), copies: copies)
    }

    /// `support-matrix-1.0.arazzo.yaml`, which uses every expression source, Reusable Objects, a `$ref` to
    /// `components.inputs`, `goto` and `dependsOn`, repeated the same way: validation that resolves references.
    static func largeWithReferences(copies: Int = 100) -> Arazzo.Document {
        let text = try! String(
            contentsOf: directory.appendingPathComponent("support-matrix-1.0.arazzo.yaml"), encoding: .utf8)
        return large(from: try! Arazzo.Document(yaml: text), copies: copies)
    }

    /// `document` with its workflows repeated `copies` times; copies after the first get new IDs, and their
    /// references keep pointing at the first copy's workflows, so the description stays valid.
    static func large(from original: Arazzo.Document, copies: Int) -> Arazzo.Document {
        var document = original
        let workflows = document.workflows
        document.workflows = (0..<copies).flatMap { copy in
            workflows.map { workflow in
                var workflow = workflow
                if copy > 0 { workflow.workflowId += "\(copy)" }
                return workflow
            }
        }
        return document
    }
}

let expressions = [
    "$url", "$method", "$statusCode", "$request.header.Authorization", "$request.query.page",
    "$request.body#/customer/id", "$response.body#/data/0/id", "$inputs.customer.firstName",
    "$steps.checkLoanCanBeProvided.outputs.eligibilityCheckRequired", "$workflows.apply.outputs.loanId",
    "$sourceDescriptions.BnplApi.url", "$components.parameters.page",
]

let conditions = [
    "$statusCode == 200",
    "$statusCode == 200 && $response.body#/pets/0/id == 1",
    "$response.header.Content-Type == 'application/json' || $statusCode >= 400",
    "!($inputs.count < 10) && $steps.login.outputs.token != null",
]

func evaluationContext() -> Arazzo.EvaluationContext {
    var context = Arazzo.EvaluationContext()
    context.statusCode = 200
    context.response = .init(
        headers: ["Content-Type": "application/json"],
        body: ["pets": .array((0..<50).map { ["id": .number(Double($0)), "status": "available"] })])
    context.inputs = ["count": 12, "host": "example.com", "status": "available"]
    context.stepOutputs = ["login": ["token": "abc"], "create": ["id": 42]]
    return context
}

let benchmarks: @Sendable () -> Void = {
    Benchmark.defaultConfiguration = .init(
        metrics: [.wallClock, .cpuTotal, .mallocCountTotal, .peakMemoryResident, .retainCount],
        // Exact counts and microseconds, so a change of a few percent shows up in a comparison.
        timeUnits: .microseconds,
        units: [.mallocCountTotal: .count, .retainCount: .count],
        maxDuration: .seconds(2),
        maxIterations: 1_000
    )

    // MARK: Decoding and encoding

    Benchmark("Decode YAML, published examples") { benchmark in
        for text in Fixtures.yaml { blackHole(try Arazzo.Document(yaml: text)) }
    }

    let large = Fixtures.large()
    let largeJSON = try! large.jsonData(prettyPrinted: false)
    let largeYAML = try! large.yamlString()

    Benchmark("Decode JSON, large") { benchmark in
        blackHole(try Arazzo.Document(json: largeJSON))
    }

    Benchmark("Decode YAML, large") { benchmark in
        blackHole(try Arazzo.Document(yaml: largeYAML))
    }

    Benchmark("Decode JSON with JSONDecoder, large") { benchmark in
        blackHole(try JSONDecoder().decode(Arazzo.Document.self, from: largeJSON))
    }

    Benchmark("Encode JSON, large") { benchmark in
        blackHole(try large.jsonData(prettyPrinted: false))
    }

    #if ARAZZO_SERIALIZATION
    let largeBytes = Array(largeJSON)
    Benchmark("Decode JSON with Swift Serialization bridge, large") { benchmark in
        blackHole(try ArazzoSerialization.decode(largeBytes))
    }

    Benchmark("Encode JSON with Swift Serialization bridge, large") { benchmark in
        blackHole(try ArazzoSerialization.encode(large))
    }
    #endif

    Benchmark("Encode YAML, large") { benchmark in
        blackHole(try large.yamlString())
    }

    #if ARAZZO_UPSTREAM_SERIALIZATION
    let upstreamBytes = Array(largeJSON)
    precondition(try! UpstreamCodecs.decodeJSON(upstreamBytes) == large)
    precondition(try! UpstreamCodecs.decodeYAML(largeYAML) == large)
    precondition(try! UpstreamCodecs.decodeJSON(UpstreamCodecs.encodeJSON(large)) == large)
    precondition(try! UpstreamCodecs.decodeYAML(UpstreamCodecs.encodeYAML(large)) == large)
    let documentValue = try! JSONValueEncoder().encode(large)
    let selectedIDs = try! JSONPath("$.workflows[*].workflowId").values(in: documentValue)
    let workflowIDs = try! UpstreamCodecs.decodeWorkflowIDs(selectedIDs)
    precondition(workflowIDs == large.workflows.map(\.workflowId))
    precondition(try! UpstreamCodecs.encodeWorkflowIDs(workflowIDs) == .array(selectedIDs))

    Benchmark("Decode JSON via upstream Serialization, large") { _ in
        blackHole(try UpstreamCodecs.decodeJSON(upstreamBytes))
    }
    Benchmark("Encode JSON via upstream Serialization, large") { _ in
        blackHole(try UpstreamCodecs.encodeJSON(large))
    }
    Benchmark("Decode YAML via upstream Serialization, large") { _ in
        blackHole(try UpstreamCodecs.decodeYAML(largeYAML))
    }
    Benchmark("Encode YAML via upstream Serialization, large") { _ in
        blackHole(try UpstreamCodecs.encodeYAML(large))
    }
    let selectedIDsArray = JSONValue.array(selectedIDs)
    Benchmark("Decode workflow IDs with JSONValueDecoder") { _ in
        blackHole(try JSONValueDecoder().decode([String].self, from: selectedIDsArray))
    }
    Benchmark("Decode workflow IDs with CommonJSONValueDecoder") { _ in
        blackHole(try UpstreamCodecs.decodeWorkflowIDs(selectedIDs))
    }
    Benchmark("Encode workflow IDs with JSONValueEncoder") { _ in
        blackHole(try JSONValueEncoder().encode(workflowIDs))
    }
    Benchmark("Encode workflow IDs with CommonJSONValueEncoder") { _ in
        blackHole(try UpstreamCodecs.encodeWorkflowIDs(workflowIDs))
    }
    #endif

    // MARK: Validation and resolution

    Benchmark("Validate, published examples") { benchmark in
        for document in Fixtures.documents { blackHole(document.validate()) }
    }

    Benchmark("Validate, large") { benchmark in
        blackHole(large.validate())
    }

    let largeWithReferences = Fixtures.largeWithReferences()
    precondition(largeWithReferences.validate().isEmpty, "The repeated support-matrix description must stay valid.")

    Benchmark("Validate, large with components and references") { benchmark in
        blackHole(largeWithReferences.validate())
    }

    Benchmark("Execution order and effective parameters, large") { benchmark in
        for workflow in large.workflows {
            blackHole(try workflow.executionOrder(components: large.components))
            for step in workflow.steps { blackHole(try large.effectiveParameters(for: step, in: workflow)) }
        }
    }

    // MARK: Expressions

    Benchmark("Parse runtime expressions", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations {
            for expression in expressions { blackHole(try Arazzo.RuntimeExpression(expression)) }
        }
    }

    Benchmark("Parse conditions", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) { benchmark in
        for _ in benchmark.scaledIterations {
            for condition in conditions { blackHole(try Arazzo.Condition(condition)) }
        }
    }

    let context = evaluationContext()
    let parsedConditions = conditions.map { try! Arazzo.Condition($0) }

    Benchmark("Evaluate conditions", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) { benchmark in
        for _ in benchmark.scaledIterations {
            for condition in parsedConditions { blackHole(try? condition.evaluate(in: context)) }
        }
    }

    // A `simple` Criterion parses its condition on every evaluation; a `Condition` parsed once does not. The pair
    // shows what reusing the parsed form saves.
    let simpleCriteria = conditions.map { Arazzo.Criterion.simple($0) }

    Benchmark(
        "Evaluate simple criteria, parsing each time",
        configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)
    ) { benchmark in
        for _ in benchmark.scaledIterations {
            for criterion in simpleCriteria { blackHole(criterion.isSatisfied(in: context)) }
        }
    }

    let parsedExpressions = expressions.map { try! Arazzo.RuntimeExpression($0) }

    Benchmark("Resolve runtime expressions", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations {
            for expression in parsedExpressions { blackHole(context.resolve(expression)) }
        }
    }

    let template = Arazzo.ExpressionTemplate("https://{$inputs.host}/pets/{$steps.create.outputs.id}?s={$statusCode}")

    Benchmark("Render expression template", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations { blackHole(template.render { context.resolve($0) }) }
    }

    let criterion = Arazzo.Criterion(
        context: try! .init("$response.body"), condition: "$.pets[?@.status == '{$inputs.status}']", type: .jsonPath)

    Benchmark("Evaluate JSONPath criterion", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations { blackHole(criterion.isSatisfied(in: context)) }
    }

    // The criterion above renders its template and compiles the JSONPath on every evaluation; a compiled path
    // reused against the same body is the floor it could reach.
    let compiled = try! JSONPath("$.pets[?@.status == 'available']")
    let body = context.response!.body!

    Benchmark("Query a compiled JSONPath", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations { blackHole(try compiled.values(in: body).isEmpty) }
    }

    let regexCriterion = Arazzo.Criterion(
        context: try! .init("$response.header.Content-Type"), condition: "^application/(json|.+\\+json)$",
        type: .regex)

    Benchmark(
        "Evaluate regex criterion, compiling each time",
        configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)
    ) { benchmark in
        for _ in benchmark.scaledIterations { blackHole(regexCriterion.isSatisfied(in: context)) }
    }

    let compiledRegex = try! Regex("^application/(json|.+\\+json)$")

    Benchmark("Match a compiled regex", configuration: .init(timeUnits: .nanoseconds, scalingFactor: .kilo)) {
        benchmark in
        for _ in benchmark.scaledIterations { blackHole(try compiledRegex.firstMatch(in: "application/json") != nil) }
    }
}
