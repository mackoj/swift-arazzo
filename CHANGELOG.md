# Changelog

## 1.2.0 (2027-01-02)

- swift-jsonpath 1.2 is now the minimum. `ArazzoKit` re-exports it, so its source breaks reach clients: the closure of
  `JSONValue.map(_:_:)` returns `.replace(_:)` or `.remove`, and a `switch` over every `JSONValue` case needs
  `.unsignedInteger`. Its [migration notes](https://github.com/mackoj/swift-jsonpath#migrating-from-11) list the rest.
- A simple condition compares integers from `Int.max` to `UInt64.max` exactly, in the data and in the condition. They
  were rounded to a `Double`, so a 64-bit identifier could equal a different one.

## 1.1.0 (2027-01-01)

Apple platforms down to macOS 13, iOS 16, tvOS 16, watchOS 9 and visionOS 1, instead of OS 26: swift-yaml 1.1.0 no
longer needs it. That version is now the minimum; since 1.0.2 swift-yaml also rejects an unclosed collection in a flow
mapping (`{{`), which made it loop without end. No API change.

## 1.0.0 (2026-12-08)

The first stable release: 1.x keeps this API. It is 1.0.0-rc.1 with the README and site installing 1.0.0; the rc
section below lists everything that changed since 0.3.0, and [the migration guide](docs/migrating-to-1.0.md) shows it
in code.

## 1.0.0-rc.1 (2026-12-08)

The public API that 1.0 keeps (#42). Breaking by design: each change below has a one-line replacement, and
[the migration guide](docs/migrating-to-1.0.md) shows each one in code, from 0.1.x on.

### Evaluation outcomes (#26)

`evaluate` on a `Criterion`, `Condition`, `Selector`, `Value` or `OutputValue`, and `RequestBody.resolvedPayload`,
return their result when they can and otherwise throw `Arazzo.EvaluationError` only (typed throws):

- `.malformed(String)`: an expression, condition, regular expression or selector that does not parse, or a typed
  criterion without a `context`.
- `.missingData(RuntimeExpression)`: the runtime value an expression reads is absent.
- `.unsupported(ExpressionType.Kind)`: a query language nothing here evaluates, such as XPath without a
  `QueryEvaluator`.

**Behaviour change:** absent runtime data used to become `null` silently; it now throws `.missingData`. A comparison
with the literal `null` still treats absent data as `null`, so `$response.body#/next == null` keeps testing for
absence. `isSatisfied` and `areSatisfied` are unchanged: any error fails the criterion.

| 0.x | 1.0 |
|---|---|
| `EvaluationError.unsupportedQueryLanguage(kind)` | `EvaluationError.unsupported(kind)` |
| `EvaluationError.invalidRegularExpression`, `.invalidSelector`, `.missingContext` | `EvaluationError.malformed(message)` |
| `EvaluationError.nullContext` | not thrown: a JSON `null` context makes the criterion `false` |
| `Condition.EvaluationError` | removed (it was never thrown); see `Arazzo.EvaluationError` |
| `Condition.value(in:)` | `Condition.evaluate(in:)` |
| `RuntimeExpressionResolver.resolve(_:) throws -> JSONValue?` | `resolve(_:) -> JSONValue?`: return `nil` for absent data |
| `ExpressionTemplate.render(_:) rethrows` | `render(_:) throws(Failure)`: a non-throwing closure needs no `try` |
| `BuiltInQueries.jsonPath(_:version:)`, `.dialect(for:)` | `JSONPath(_:dialect:)` from swift-jsonpath |

### Validation diagnostics (#25)

- `ValidationIssue.kind`: `.invalid` when the document is at fault, `.unsupported` when it is valid but uses something
  this library does not fully handle. An `arazzo` version the library does not model is now `.unsupported`.
- `ValidationIssue.workflowId` and `stepId` name the workflow and step the issue's `path` falls in.
- `ValidationReporter.unsupported(_:_:)` reports an unsupported feature from a custom rule.

| 0.x | 1.0 |
|---|---|
| `ValidationIssue(severity:path:message:rule:)` | source compatible: the initializer gains `kind`, `workflowId` and `stepId`, with defaults (the API digester reports the old one as removed) |
| `ValidationReporter.report(severity, path, message)` | `report.error(path, message)` or `report.warning(path, message)` |
| `Validator.blank` | `Validator(rules: [])` |
| `validateOrThrow() throws` | `validateOrThrow() throws(ValidationError)`: `catch` binds it without a cast |

### One way to do each thing

| 0.x | 1.0 |
|---|---|
| `Document(contentsOf: Data)` | `Document(jsonOrYAML: Data)` (the old name read like Foundation's URL initializer) |
| `RuntimeExpression.isValid(_:)` | `(try? RuntimeExpression(text)) != nil` |
| `Components.noComponents` | `Components()` |
| `AnyCodingKey`, `JSONValue.embeddedStringValue`, `SpecificationVersion.supportedFeatureSets` | internal; `isSupported` answers the version question |

### Validation follows the 1.1 schema (#24)

The Arazzo 1.1 JSON Schema's test suite is vendored and checked document by document (README, "Against the
specification's schema tests"). Three things it rejects are now errors:

- a repeated entry in a workflow's or a step's `dependsOn` (was not reported);
- `correlationId` on a step whose `action` is not `receive` (was a warning);
- `action` or `correlationId` on a step that runs a workflow (was a warning).

### Also

- [ADR 1](docs/adr/0001-typed-errors-and-evaluation-outcomes.md) records the error rule: an error that comes from
  this library is typed; decoding, encoding and a `QueryEvaluator` stay untyped.
- CI runs only when a change touches Swift, on Swift 6.4.3; `Consumer/` builds the three products as a client would.
- Contributions are open: `CONTRIBUTING.md`, a Code of Conduct, `SECURITY.md` and issue and pull request templates.
- The README's "Support by specification version" table states what each part of Arazzo 1.0 and 1.1 decodes,
  validates and evaluates, each row proven by a test.
- Benchmarks for the 1.0 hot paths, with macOS and Linux baselines in `Benchmarks/Baselines/`.
