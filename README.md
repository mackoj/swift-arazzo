# swift-arazzo

[![CI](https://github.com/mackoj/swift-arazzo/actions/workflows/ci.yml/badge.svg)](https://github.com/mackoj/swift-arazzo/actions/workflows/ci.yml)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fmackoj%2Fswift-arazzo%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/mackoj/swift-arazzo)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fmackoj%2Fswift-arazzo%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/mackoj/swift-arazzo)

A Swift library for reading, writing, building and validating
[Arazzo](https://www.openapis.org/arazzo-specification) descriptions — the OpenAPI Initiative's
specification for describing sequences of API calls (workflows). Overview and examples:
[mackoj.github.io/swift-arazzo](https://mackoj.github.io/swift-arazzo/).

In the spirit of [OpenAPIKit](https://github.com/mattpolzin/OpenAPIKit): strongly-typed `Codable`
models for every object of the specification, with validation for the rules the type system
cannot express.

- **Arazzo 1.0.x and 1.1.x** — including 1.1's AsyncAPI steps (`channelPath`, `action`,
  `correlationId`, `timeout`, step `dependsOn`), Selector Objects, Expression Type Objects,
  `querystring` parameters and `$self`.
- **Linux first-class.** The core `ArazzoKit` module has **no third-party dependencies** and imports
  `FoundationEssentials` when available, so on Linux it links `libFoundationEssentials` only
  (no ICU payload). On Apple platforms it uses `Foundation`.
- **Swift 6**, strict concurrency and strict memory safety, everything `Sendable` and `Hashable`; parsing and
  resolution use typed throws, so a `catch` gets the concrete error.
- **Runtime expressions** parsed into a typed AST following the spec's ABNF, plus embedded
  `{$expression}` templates.
- **Simple conditions** (`$statusCode == 200 && $response.body#/id != null`) parsed and evaluated
  with the spec's comparison semantics; regex and **JSONPath** criteria evaluated natively; a plug-in
  point for XPath.
- **A complete JSONPath engine**, [swift-jsonpath](https://github.com/mackoj/swift-jsonpath) (pure Swift,
  no Foundation): RFC 9535 — passing all 715 cases of the official compliance test suite — and the
  Jayway dialect, passing the full Sextant / Jayway test suite. Used for `jsonpath` criteria,
  selectors and payload replacements, and re-exported by `ArazzoKit`.
- **Validation**: ~18 built-in rules (MUST → error, SHOULD → warning) reporting JSON Pointer paths,
  and an API for custom rules.
- **Resolution helpers**: reusable components, effective parameters/actions after workflow-level
  overrides, and a dependency-respecting step execution order.
- A **result-builder DSL** (`ArazzoKitBuilder`) that writes documents in Swift with `if`, `for` and
  helper functions, producing a plain `Arazzo.Document`.
- Optional **YAML** support (`ArazzoKitYAML`, built on [swift-yaml](https://github.com/mackoj/swift-yaml), pure Swift) that
  preserves key order, behind the `YAML` package trait (enabled by default).
- An opt-in **Swift Serialization** JSON adapter (`ArazzoKitSerialization`) for Arazzo descriptions.

## Installation

```swift
dependencies: [
    .package(url: "https://github.com/mackoj/swift-arazzo.git", from: "1.0.0"),
],
targets: [
    .target(name: "MyTool", dependencies: [
        .product(name: "ArazzoKit", package: "swift-arazzo"),
        .product(name: "ArazzoKitYAML", package: "swift-arazzo"), // optional
        .product(name: "ArazzoKitBuilder", package: "swift-arazzo"), // optional
    ]),
]
```

Requires Swift 6.4+. Platforms: Linux, macOS 26+, iOS 26+, tvOS 26+, watchOS 26+, visionOS 26+ (0.1.x supports
macOS 13+ and Swift 6.0, on Yams).
Upgrading from 0.x: the [migration guide](docs/migrating-to-1.0.md) gives each breaking change a before and after,
and [CHANGELOG.md](CHANGELOG.md) lists them as tables.

YAML support is the `YAML` [package trait](https://docs.swift.org/swiftpm/documentation/packagemanagerdocs/packagetraits),
enabled by default. Opt out to avoid building swift-yaml; `ArazzoKitYAML` is then empty and
JSON remains available through `ArazzoKit`:

```swift
.package(url: "https://github.com/mackoj/swift-arazzo.git", from: "1.0.0", traits: []),
```

| Product         | Depends on                         | Purpose                                  |
|-----------------|------------------------------------|------------------------------------------|
| `ArazzoKit`     | [swift-jsonpath](https://github.com/mackoj/swift-jsonpath), FoundationEssentials | Models, expressions, evaluation, validation |
| `ArazzoKitYAML` | `ArazzoKit`, swift-yaml (`YAML` trait) | YAML decoding/encoding                   |
| `ArazzoKitBuilder` | `ArazzoKit`                     | Result-builder DSL for writing documents |
| `ArazzoKitSerialization` | `ArazzoKit`, swift-serialization (`Serialization` trait) | JSON adapter for Swift Serialization |

### Swift Serialization (opt-in)

The experimental adapter uses official [swift-serialization 0.1.x](https://github.com/swiftlang/swift-serialization)
(0.1.0 or later within that minor release)
and is off by default. It requires Swift 6.4 and, on Apple platforms, deployment target 27. Set
`SWIFT_SERIALIZATION=1` **for every SwiftPM resolve, build and test**, and enable the trait in the consuming package.
The opt-in manifest selects the `feature/swift-serialization-trait` branches of
[swift-jsonpath](https://github.com/mackoj/swift-jsonpath/pull/22) and
[swift-yaml](https://github.com/mackoj/swift-yaml/pull/14), with their `Serialization` traits enabled.
These branches are unreleased and may change. The default manifest continues to use their 1.x releases.

**SwiftPM release limitation:** a versioned package cannot depend on branch-based dependencies. Until the upstream
integrations are released and Arazzo switches to version requirements, use a local checkout or a branch dependency on
Arazzo for the opt-in; do not rely on a versioned Arazzo release for this configuration. For a local checkout:

```swift
.package(name: "swift-arazzo", path: "../swift-arazzo", traits: ["YAML", "Serialization"]),
// In the target dependencies:
.product(name: "ArazzoKitSerialization", package: "swift-arazzo"),
```

Omit `YAML` to opt out of building Arazzo's YAML product. Both upstream branch dependencies still enable their
`Serialization` traits in this experimental configuration. Without the environment variable, swift-serialization is
not declared and the existing platform floors remain 26; the variable is needed because a package manifest cannot
inspect selected traits. Use separate clean checkouts when switching modes: SwiftPM can retain a resolved release
checkout that has no `Serialization` trait and fail before re-resolving. Alternatively reset the affected package's
SwiftPM workspace and remove its generated `Package.resolved` before switching; resetting removes build artifacts
and edit-mode state.
For this repository's tests run `SWIFT_SERIALIZATION=1 swift test --traits YAML,Serialization`.

```swift
import ArazzoKitSerialization

let bytes = try ArazzoSerialization.encode(document)
let decoded = try ArazzoSerialization.decode(bytes, options: .init(strict: true))
```

`ArazzoSerialization.Document` wraps an existing `Arazzo.Document` and conforms to swift-serialization's
`JSONSerializable` and `JSONDeserializable`, so it can also be used with `JSONSerializer` and `JSONDeserializer`.
It uses the existing Codable models and an intermediate ordered JSON tree, not direct model conformances. The wrapper
decodes leniently; use `decode(_:options:)` for strict mode. It handles JSON only; YAML still uses `ArazzoKitYAML`.
Errors from the adapter are `SerializationError` or `DeserializationError`. Existing Codable APIs are unchanged.
Non-finite numbers are rejected on encoding rather than written as JSON `null`.

## Usage

### Decoding

```swift
import ArazzoKit
import ArazzoKitYAML

let document = try Arazzo.Document(yaml: yamlString)          // YAML (or JSON) text
let document = try Arazzo.Document(json: data)                // JSON, no YAML library needed
let document = try Arazzo.Document(jsonOrYAML: data)          // sniffs JSON vs YAML

// Or with any Decoder:
let document = try JSONDecoder().decode(Arazzo.Document.self, from: data)
```

Decoding is **lenient by default**: unknown properties are ignored, fields that do not apply to an
action's `type` (such as `retryLimit` on a `goto`) are dropped, and runtime expressions that do not
parse are kept as `RuntimeExpression.Kind.invalid` so that one typo does not stop you from reading a
document — `validate()` reports them. Opt into **strict** decoding to reject unknown
properties, fields irrelevant to an action's `type`, and invalid expressions:

```swift
let document = try Arazzo.Document(yaml: yamlString, options: .init(strict: true))

// With your own decoder:
decoder.userInfo[Arazzo.DecodingOptions.key] = Arazzo.DecodingOptions(strict: true)
```

Structural problems (missing required fields, mutually exclusive `operationId`/`operationPath`/
`channelPath`/`workflowId`, a `goto` without target, unknown enum values) always fail decoding
with a `DecodingError` pointing at the offending coding path.

### Navigating

```swift
let workflow = document.workflow(id: "loginUserAndRetrievePet")!
let step = workflow.step(id: "getPetStep")!

switch step.target {
case .operationId(let id):    print("calls", id)
case .operationPath(let path): print("calls", path)
case .channelPath(let path):   print("async channel", path)
case .workflowId(let id):      print("runs workflow", id)
}

// Structured view of what the step targets:
if case .path(let source, let pointer, _)? = step.target.operationReference {
    print(source, pointer?.tokens ?? [])   // petstore ["paths", "/pet/findByStatus", "get"]
}

for case .inline(let parameter) in step.parameters {
    print(parameter.name, parameter.location?.rawValue ?? "-", parameter.value)
}

if case .selector(let selector)? = step.outputs["petId"] {
    print(selector.context, selector.selector, selector.type.kind)
}

document.info[extension: "x-owner"]      // specification extensions on every extensible object
```

Map-typed fields (`outputs`, `components.*`, JSON Schema properties, extensions) are
`OrderedDictionary`, so the document's key order survives JSON and YAML round trips
(`Arazzo.Document(json:)` / `jsonData()` use the order-preserving `JSONValueDecoder` / `JSONValueEncoder`;
Foundation's `JSONDecoder` does not expose keys in order). `Any`-typed fields
(payloads, literal values, extensions) are `JSONValue`. Workflow `inputs` are kept losslessly as
`Arazzo.JSONSchema` with accessors for `type`, `properties`, `required` and `$ref`.

### Building and encoding

```swift
let document = Arazzo.Document(
    info: .init(title: "Pets", version: "1.0.0"),
    sourceDescriptions: [.init(name: "petstore", url: "https://example.com/openapi.yaml", type: .openapi)],
    workflows: [
        .init(
            workflowId: "adopt",
            inputs: .object(properties: ["petId": ["type": "integer"]], required: ["petId"]),
            steps: [
                .init(
                    stepId: "getPet",
                    target: .operationId("getPetById"),
                    parameters: [.inline(.init(name: "petId", in: .path, value: "$inputs.petId"))],
                    successCriteria: [.simple("$statusCode == 200")],
                    onFailure: [.inline(.retry(name: "retry", after: 2, limit: 3))],
                    outputs: ["name": "$response.body#/name"]
                ),
            ],
            outputs: ["adoptedName": "$steps.getPet.outputs.name"]
        ),
    ]
)

let json = try document.jsonData(prettyPrinted: true)
let yaml = try document.yamlString()
```

### Building with the result builder

`ArazzoKitBuilder` writes the same document with result builders. The result is a plain
`Arazzo.Document`, equal to the one above, so encoding and `validate()` work on it unchanged:

```swift
import ArazzoKitBuilder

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
```

Bodies accept `if`, `switch`, `for` and `if #available`, so a document can be generated from data,
and a helper that returns a `Step` or an `[any StepComponent]` group drops into any body:

```swift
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
        Parameter("page", in: .query, value: 1)               // components.parameters.page
        FailureAction.retry("backoff", after: 5, limit: 10)   // components.failureActions.backoff
    }
}
```

Collections go in the body; scalar fields go in the initialiser or a modifier (`.description`,
`.timeout`, `.dependsOn`, `.async(.receive, correlationId:)` on a step, `.inputs` and `.dependsOn` on a
workflow). `Parameter.reference("page", value: 2)` and `OnFailure.reference("backoff")` become
Reusable Objects. In `Components`, a definition is keyed by its name unless
`.componentKey("traceId")` says otherwise. The builder checks nothing: `validate()` reports problems
as for a decoded document. A keyed field keeps the last value written, so of two `Output("name", …)`
in one step only the second remains.

The builder types are top-level, so `Workflow` or `Step` may clash with types of your own. The model
types take the same bodies under names that cannot clash, with their scalar fields as parameters, and
model values go into any body:

```swift
let workflow = Arazzo.Workflow("adopt", summary: "Adopt a pet") {
    Arazzo.Step("getPet", target: .operationId("getPetById"), timeout: 5_000) {
        Arazzo.Parameter(name: "petId", in: .path, value: "$inputs.petId")
        Arazzo.Criterion.simple("$statusCode == 200")
    }
}
```

Handles write runtime expressions for you, so renaming an input or a step renames every reference:

```swift
let adopt = Arazzo.Document {
    Workflow("adopt") {
        let petId = Input("petId", schema: ["type": "integer"], required: true)
        petId
        let getPet = Step("getPet", operationId: "getPetById") {
            Parameter("petId", in: .path, value: petId.expression)    // $inputs.petId
            Output("name", "$response.body#/name")
        }
        getPet
        Output("adoptedName", getPet.output("name"))                  // $steps.getPet.outputs.name
    }
}
```

A handle bound with `let` must also be listed on its own line (`getPet` above) to be part of the
body: a result builder only collects expressions. `output("name")` cannot check that the step
declares a `name` output; `validate()` warns when it does not.

### Validation

```swift
for issue in document.validate() {
    print(issue)   // [error] /workflows/0/steps/1/operationId: operationId references unknown source description 'petstoreDescription'. (step-targets)
}

try document.validateOrThrow()                       // throws Arazzo.ValidationError on errors
try document.validateOrThrow(failingOn: .warning)    // ...or on warnings too
```

One call reports every issue. Each has a `severity` (`.error` for a MUST rule, `.warning` for a SHOULD rule or a
likely mistake), a `kind` (`.invalid` when the document is at fault, `.unsupported` when it is valid but uses
something this library does not fully handle, such as an `arazzo` version it does not model), a `path` (a JSON
Pointer to the field), the `workflowId` and `stepId` that path falls in, the `rule` that raised it and a `message`.
Match on everything but the message, which may be reworded.

Built-in rules include: unique `sourceDescriptions` names / `workflowId`s / `stepId`s (and their
recommended patterns), resolvable `operationId` / `operationPath` / `channelPath` / `workflowId`
targets (including the "qualify `operationId` when there are several sources" rule), workflow and
step `dependsOn` resolution and cycle detection, parameter `in` rules (required for operations,
forbidden in actions, no duplicates by `name`+`in`, `querystring` vs `query`), reusable
`$components` references of the right type, `goto`/`retry` targets, non-negative `retryAfter` /
`retryLimit` / `timeout`, criteria (`context` required with `type`, simple conditions parse, regexes
compile, Expression Type versions allowed), selector and payload-replacement checks, output and
component key patterns, `$ref` to `components.inputs`, and runtime-expression references (unknown
steps/outputs/inputs/workflows/sources/components, forward references in sequential workflows,
broken embedded `{$…}` expressions, non-ABNF dotted paths). Using 1.1 features in a document that
declares `arazzo: 1.0.x` produces warnings.

Custom rules:

```swift
let summaries = Arazzo.ValidationRule("workflow-summary") { document, report in
    for (index, workflow) in document.workflows.enumerated() where workflow.summary == nil {
        report.warning("/workflows/\(index)", "Every workflow should have a summary.")
    }
}
let issues = document.validate(using: .default.adding(summaries).removing("async-steps"))
```

A rule reports with `report.error`, `report.warning` or `report.unsupported`; validation fills in the
`workflowId` and `stepId` from the path.

#### Reporting and fixing a broken reference

[`adopt-pet.arazzo.yaml`](Tests/ArazzoKitTests/Fixtures/adopt-pet.arazzo.yaml) passes the pet found by its first step
to its second. Mistype the first step's ID in that reference and validation reports where:

```swift
let typo = yaml.replacing("$steps.findPet.outputs.petId", with: "$steps.findPets.outputs.petId")
for issue in try Arazzo.Document(yaml: typo).validate() {
    print(issue.path)      // /workflows/0/steps/1/parameters/0/value
    print(issue.message)   // '$steps.findPets.outputs.petId' references unknown step 'findPets' in workflow 'adoptPet'.
}
```

The path is a JSON Pointer into the document: the first workflow's second step, its first parameter's `value`. Correct
the step ID there and `validate()` returns no issues. The same workflow written as
[JSON](Tests/ArazzoKitTests/Fixtures/adopt-pet.arazzo.json) or with `ArazzoKitBuilder` decodes to an equal model and
gets the same report. With the builder, take the reference from the step's handle instead of writing it:
`findPet.output("petId")` always names the step it came from.

### Runtime expressions

```swift
let expression = try Arazzo.RuntimeExpression("$steps.login.outputs.token#/access")
expression.kind   // .steps(stepId: "login", outputName: "token", pointer: /access)

let template = Arazzo.ExpressionTemplate("https://{$inputs.host}/pets/{$steps.create.outputs.id}")
template.expressions        // [$inputs.host, $steps.create.outputs.id]
template.render { context.resolve($0) }
```

`RuntimeExpression.init(_:)` and `Condition.init(_:)` throw only their `ParseError` (typed throws), so a `catch` binds
it without a cast. Every error that comes from this library is typed the same way; decoding, encoding and a
`QueryEvaluator` throw untyped errors because theirs come from elsewhere ([ADR 1](docs/adr/0001-typed-errors-and-evaluation-outcomes.md)).

Editors can highlight and diagnose expressions in place: `locatedSegments` pairs each segment with its
range in `rawValue`, and a `ParseError` carries the `range` of the offending text in its `expression`.

```swift
template.locatedSegments.map { template.rawValue[$0.range] }
// ["https://", "{$inputs.host}", "/pets/", "{$steps.create.outputs.id}"]

let error = Arazzo.RuntimeExpression(lenient: "$steps.login.token").parseError!
error.expression[error.range]   // ".token"
```

The parser follows the specification's ABNF. As a convenience (and because the specification's own
examples use it) dotted paths after `body`/`payload` are accepted —
`$response.body.data.id` ≡ `$response.body#/data/id` — and flagged by validation.

### Evaluating criteria

```swift
var context = Arazzo.EvaluationContext()
context.statusCode = 200
context.response = .init(headers: ["Content-Type": "application/json"], body: ["pets": [["id": 1]]])
context.stepOutputs = ["login": ["token": "abc"]]

try Arazzo.Condition("$statusCode == 200 && $response.body#/pets/0/id == 1").evaluate(in: context)  // true
step.successCriteria?.areSatisfied(in: context)
```

Simple conditions follow the specification: string comparisons are case-insensitive, numeric
strings are coerced for numeric comparisons, and `null` only equals itself. `regex` criteria are
evaluated with Swift `Regex`.

`evaluate` returns `true` or `false` when it can decide, and otherwise throws one
`Arazzo.EvaluationError` (typed throws), so a caller can tell why a criterion did not pass:

| Outcome | What `evaluate` does | Example |
|---|---|---|
| Not satisfied | returns `false` | `$statusCode == 200` with a 404 |
| Malformed | throws `.malformed(message)` | `$statusCode === 200`; a regex that does not compile; a typed criterion without `context` |
| Missing data | throws `.missingData(expression)` | `$statusCode == 200` before there is a response; an input that was not given |
| Unsupported | throws `.unsupported(kind)` | an `xpath` criterion without a `QueryEvaluator` for XPath |

Missing data is not JSON `null`: `$response.body#/next > 1` throws when the body has no `next`, and is
`false` when `next` is `null`. Compared with the literal `null`, absent data counts as `null`, so
`$response.body#/next == null` tests for absence. As the specification says, a criterion that cannot
be evaluated fails: `isSatisfied` and `areSatisfied` return `false` for every error.

```swift
do {
    let passed = try criterion.evaluate(in: context)
} catch .missingData(let expression) {
    print("\(expression) has no value yet")
} catch {
    print(error)   // .malformed or .unsupported
}
```

`jsonpath` criteria, Selector Objects and payload replacement targets use the built-in JSONPath
engine. The Expression Type version picks the dialect: `rfc9535` (the default) is strict RFC 9535;
`draft-goessner-dispatch-jsonpath-00` uses the Goessner-derived Jayway dialect (`[?(...)]`, `in`,
`=~`, `.length()`, ...). A selector matching several nodes yields an array of their values.
Embedded `{$...}` expressions in a `jsonpath` or `xpath` condition or selector are substituted
before it is compiled; a string is inserted as its text, so quote it (`'{$inputs.lang}'`).

```swift
let criterion = Arazzo.Criterion(context: try .init("$response.body"),
                                 condition: "$.pets[?@.status == '{$inputs.status}']", type: .jsonPath)
criterion.isSatisfied(in: context)

let payload = try step.requestBody?.resolvedPayload(in: context)   // expressions, selectors and replacements applied
```

> **Note:** under RFC 9535 a filter applied to an object tests the object's *members*, so the
> specification's own example `$[?count(@.pets) > 0]` never matches `{"pets": [...]}` – write
> `$.pets[0]` (or use the Goessner version, where Jayway semantics test the object itself).

XPath needs a plug-in: conform to `Arazzo.QueryEvaluator` (returning `true` from `supports` only for
the languages you handle). `EvaluationContext` is a ready-made `RuntimeExpressionResolver`; conform
your own runtime to the protocol to evaluate against live state.

### JSONPath on its own

The engine lives in [swift-jsonpath](https://github.com/mackoj/swift-jsonpath) and is re-exported by
`ArazzoKit`, so `JSONValue`, `JSONPath`, `JSONPointer` and the Codable bridge are available directly:

```swift
import JSONPath

let document = try JSONValue(parsing: json)                    // order-preserving JSON parser
let path = try JSONPath("$.store.book[?@.price < 10].title")   // RFC 9535 (default)
try path.values(in: document)                                   // ["Sayings of the Century", "Moby Dick"]
try path.paths(in: document)                                    // [$['store']['book'][0]['title'], ...]

let jayway = try JSONPath("$.store.book[?(@.author =~ /.*REES/i)].price", dialect: .jayway)   // [8.95]
let count = try JSONPath("$.store.book.length()", dialect: .jayway)                         // [3]

var mutable = document
try mutable.replace(JSONPath("$..price"), with: 0)
try mutable.remove(JSONPath("$.store.bicycle"))
try mutable.map(JSONPath("$..title")) { .string($0.stringValue!.uppercased()) }
try mutable.set("new", at: JSONPointer("/store/book/0/tag"))
```

| Feature | `.rfc9535` | `.jayway` |
|---|---|---|
| Names, wildcards, indices, slices, unions, descendants | ✓ | ✓ |
| Filters | `[?expr]`, members of objects | `[?(expr)]` / `[?expr]`, the object itself |
| Comparisons | strict, typed | loose (`'1' == 1`), `===`, `!==` |
| Functions in filters | `length` `count` `match` `search` `value` | same, plus path functions |
| Jayway operators | – | `=~ /re/flags`, `in`, `nin`, `contains`, `all`, `size`, `empty`, `subsetof`, `anyof`, `noneof`, `type`, `exists` |
| Path functions | – | `length()` `size()` `avg()` `sum()` `min()` `max()` `stddev()` `concat()` `append()` `keys()` `first()` `last()` `index(n)` |
| Implicit `$` (`store.book`) | – | ✓ |

### Resolution

```swift
let parameters = try document.effectiveParameters(for: step, in: workflow)        // workflow params + step overrides, reusables resolved
let onSuccess  = try document.effectiveSuccessActions(for: step, in: workflow)
let onFailure  = try document.effectiveFailureActions(for: step, in: workflow)
let inputs     = try document.resolvedInputs(for: workflow)                       // follows #/components/inputs/…
let order      = try workflow.executionOrder(components: document.components)     // honours dependsOn + $steps references
```

The resolution helpers throw only `Arazzo.ResolutionError`, and `executionOrder` only `Arazzo.Workflow.DependencyCycleError`
(typed throws).

## Specification coverage

### Support by specification version

What each operation does with each part of the specification, for Arazzo 1.0 and 1.1. **Decode** reads it into the
models (JSON with `ArazzoKit`, YAML with `ArazzoKitYAML`) and encodes it back; **Validate** is what `validate()`
reports about it; **Evaluate** is what `EvaluationContext` and the criteria and selector APIs compute. Each row's test
in [`SupportMatrixTests.swift`](Tests/ArazzoKitTests/SupportMatrixTests.swift) proves it on
[`support-matrix-1.0.arazzo.yaml`](Tests/ArazzoKitTests/Fixtures/support-matrix-1.0.arazzo.yaml) (what both versions
share) or [`async-order-1.1.arazzo.yaml`](Tests/ArazzoKitTests/Fixtures/async-order-1.1.arazzo.yaml) (what 1.1 adds).

Runtime expressions. Evaluation reports missing runtime data as `EvaluationError.missingData`; a JSON `null` is a value.

| Expression | Since | Decode | Validate | Evaluate | Test |
|---|---|---|---|---|---|
| `$url`, `$method`, `$statusCode` | 1.0 | Supported | Supported: syntax (their values exist only at run time) | Supported | [`urlMethodAndStatusCode`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$request.*`, `$response.*` (`header`, `query`, `path`, `body` with a JSON Pointer) | 1.0 | Supported | Supported: syntax | Supported: header names ignore case; `~0` and `~1` unescape | [`requestAndResponse`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$message.*` (`header`, `payload`) | 1.1 | Supported | Partial: under 1.0 the async step that receives the message is reported, not the expression | Supported | [`message`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$self` | 1.1 | Supported | Supported: a warning under 1.0, or when the document has no `$self` | Supported | [`selfURI`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$inputs.*` | 1.0 | Supported | Supported: a warning for an input the schema does not declare | Supported, with dotted paths | [`inputs`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$outputs.*` | 1.0 | Supported | Partial: not checked against the workflow's outputs | Supported | [`outputs`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$steps.*` | 1.0 | Supported | Supported: an error for an unknown step or a forward reference, a warning for an undeclared output | Supported | [`steps`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$workflows.*` | 1.0 | Supported | Supported: an error for an unknown workflow, a warning for an undeclared input or output | Supported | [`workflows`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$sourceDescriptions.*` | 1.0 | Supported | Supported: an error for an unknown source description | Partial: `name`, `url` and `type`; an operation or workflow reference is `nil`, since it needs the source document | [`sourceDescriptions`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `$components.*` | 1.0 | Supported | Supported: an error for a missing component | Supported: the component as JSON | [`components`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |

References, components and criteria. Running a workflow (calling operations, following `goto`) is out of scope.

| Feature | Since | Decode | Validate | Evaluate | Test |
|---|---|---|---|---|---|
| Reusable Objects (`reference`) to `components.parameters`, `successActions`, `failureActions` | 1.0 | Supported | Supported: an error for a missing component or one of the wrong type | Supported: `Components.resolve` | [`components`](Tests/ArazzoKitTests/SupportMatrixTests.swift), [`reusableReferences`](Tests/ArazzoKitTests/ValidationTests.swift) |
| Workflow `inputs` as `$ref` to `components.inputs` | 1.0 | Supported | Supported: an error for a missing schema | Supported: `resolvedInputs(for:)` | [`components`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| Step targets `operationId`, `operationPath`, `workflowId` | 1.0 | Supported | Supported: an error for an unknown source description or workflow | Unsupported: needs the source documents; `operationReference` splits them | [`workflowAndStepReferences`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| Workflow `dependsOn` | 1.0 | Supported | Supported: an error for an unknown or repeated workflow, or a cycle | Unsupported: no workflow ordering API | [`workflowAndStepReferences`](Tests/ArazzoKitTests/SupportMatrixTests.swift), [`workflowReferences`](Tests/ArazzoKitTests/ValidationTests.swift) |
| Step `dependsOn` | 1.1 | Supported | Supported: an error for an unknown or repeated step, or a cycle, a warning under 1.0 | Supported: `executionOrder` | [`workflowAndStepReferences`](Tests/ArazzoKitTests/SupportMatrixTests.swift), [`stepDependencyCycles`](Tests/ArazzoKitTests/ValidationTests.swift) |
| `goto` to a `stepId` or `workflowId` | 1.0 | Supported | Supported: an error for an unknown step or workflow | Unsupported: execution is out of scope | [`workflowAndStepReferences`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `simple` criteria | 1.0 | Supported | Supported: an error for a condition that does not parse | Supported | [`simpleCriteria`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `regex` criteria | 1.0 | Supported | Supported: an error for a pattern that does not compile | Supported, with Swift `Regex` | [`regexCriteria`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `jsonpath` criteria | 1.0 (`rfc9535` in 1.1) | Supported | Supported: a warning for `rfc9535` under 1.0 | Supported: passes when the path selects at least one node | [`jsonPathCriteria`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| `xpath` criteria | 1.0 | Supported | Supported: the version is checked | Unsupported: `evaluate` throws `EvaluationError.unsupported(.xPath)` and `isSatisfied` is `false`, unless a `QueryEvaluator` supports XPath | [`xPathCriteria`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |
| Selector Objects, `targetSelectorType`, `querystring`, AsyncAPI steps | 1.1 | Supported | Supported: a warning under 1.0 | Supported: JSONPath and JSON Pointer built in, XPath through a `QueryEvaluator` | [`arazzo11FeaturesAreReportedUnder10`](Tests/ArazzoKitTests/SupportMatrixTests.swift) |

### Against the specification's schema tests

The Arazzo 1.1 JSON Schema ships with a test suite: 44 documents it accepts and 30 it rejects.
[`SchemaSuiteTests`](Tests/ArazzoKitTests/SchemaSuiteTests.swift) runs all 74. ArazzoKit reports at least one error
for every document the schema rejects but one, and no error for 35 of the documents it accepts. The 10 differences
are deliberate:

- 9 documents the schema accepts break a rule it cannot express, so validation reports an error: a `channelPath` or
  `operationPath` that is not a runtime expression (the upstream `characterization-*` cases exist to show this), a
  source description named with the wrong case, a `jsonpath` condition such as `$.access_token != null` that is not
  RFC 9535, and `$response.headers.Location`, which the ABNF spells `$response.header.Location`.
- `dependsOn: []` on a step, which the schema rejects, reads as no dependencies, like an absent `dependsOn`.

### Swift types

| Arazzo object                     | Swift type                                        |
|-----------------------------------|---------------------------------------------------|
| Arazzo Specification Object       | `Arazzo.Document`                                 |
| Info Object                       | `Arazzo.Info`                                     |
| Source Description Object         | `Arazzo.SourceDescription`                        |
| Workflow Object                   | `Arazzo.Workflow`                                 |
| Step Object                       | `Arazzo.Step` (`Target`, `AsyncAction`)           |
| Parameter Object                  | `Arazzo.Parameter` (`Location`, `Arazzo.Value`)   |
| Success / Failure Action Object   | `Arazzo.SuccessAction` / `Arazzo.FailureAction`   |
| Components Object                 | `Arazzo.Components`                               |
| Reusable Object                   | `Arazzo.Reusable`, `Arazzo.ReusableOr<T>`         |
| Criterion Object                  | `Arazzo.Criterion` (`ConditionType`)              |
| (Criterion) Expression Type Object| `Arazzo.ExpressionType`, `Arazzo.SelectorType`    |
| Selector Object (1.1)             | `Arazzo.Selector`                                 |
| Request Body Object               | `Arazzo.RequestBody`                              |
| Payload Replacement Object        | `Arazzo.PayloadReplacement`                       |
| Runtime Expressions               | `Arazzo.RuntimeExpression`, `Arazzo.ExpressionTemplate` |
| JSON Schema (inputs)              | `Arazzo.JSONSchema`                               |
| Specification Extensions          | `VendorExtensions` on every extensible object     |

Out of scope (for now): fetching and parsing the referenced OpenAPI / AsyncAPI documents, executing
workflows, and an XPath engine.

## Development

```sh
swift build
swift test
```

The test suite decodes, round-trips and validates the examples published in
[OAI/Arazzo-Specification](https://github.com/OAI/Arazzo-Specification) (Apache-2.0) plus a 1.1
fixture covering every new feature, a fixture for the [support table](#support-by-specification-version), and one
workflow written as JSON, as YAML and with `ArazzoKitBuilder` that must give one model. The JSONPath engine's own tests — the
[JSONPath Compliance Test Suite](https://github.com/jsonpath-standard/jsonpath-compliance-test-suite)
and the ported [Sextant](https://github.com/KittyMac/Sextant) suite — live in
[swift-jsonpath](https://github.com/mackoj/swift-jsonpath). Validation finds a few genuine mistakes in the upstream
examples (an expression missing `.outputs.` in `bnpl-arazzo.yaml`, a misspelled source description
in the 1.1.0 specification's root example); the tests assert they are reported.

Benchmarks live in `Benchmarks/`, a separate package on
[package-benchmark](https://github.com/ordo-one/package-benchmark) (see
[Swift.org's introduction](https://www.swift.org/blog/benchmarks/)), so ArazzoKit never depends on it. They decode,
encode and validate the published examples and large generated descriptions, and parse, resolve and evaluate
expressions, conditions and criteria, with and without reusing the parsed form, measuring wall clock, CPU,
allocations, retains and peak memory. Baselines for macOS and Linux are in `Benchmarks/Baselines/`
([docs/performance.md](docs/performance.md) says how to record them):

The opt-in Swift Serialization bridge has [separate JSON comparisons](docs/performance.md); it is an interoperability
adapter, not a claimed performance improvement. The benchmark package also has an
[experimental comparison using the upstream JSONPath and YAML serialization PRs](docs/performance.md#upstream-serialization-experiments),
which are selected by the opt-in manifest.

```sh
swift package --package-path Benchmarks benchmark
# Compare a change against main:
git switch main && swift package --package-path Benchmarks --allow-writing-to-package-directory benchmark baseline update main
git switch - && swift package --package-path Benchmarks benchmark baseline compare main
```

`swift test --package-path Consumer` builds a separate package that uses the three products the way an app does, as a
dependency and through their public API only. Set `SWIFT_ARAZZO_VERSION` to a tag to test that release from GitHub
instead of the checkout.

CI runs on macOS and on Linux (Swift 6.4.3), and checks the [architecture rules](docs/architecture-rules.md) on macOS.
Pull requests also run the [swiftlang soundness checks](https://github.com/swiftlang/github-workflows) (swift-format,
DocC, API breakage, YAML, shell, symlinks) and audit the workflows with actionlint and zizmor. A draft, or a change
that only touches prose, skips the Swift jobs.

## Contributing

Contributions are welcome from everyone, through the same process and review. Bug fixes and documentation
can go straight to a pull request; new features and API changes start with an issue. [CONTRIBUTING.md](CONTRIBUTING.md)
explains how, [SECURITY.md](SECURITY.md) how to report a vulnerability privately, and everyone taking part follows the
[Code of Conduct](CODE_OF_CONDUCT.md).
