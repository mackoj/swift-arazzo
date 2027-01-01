# Migrating from 0.x to 1.0

1.0 is the API that 1.x keeps. This guide covers every source-breaking change since 0.1.3. Follow the sections for the
version you are on:

- **From 0.1.x:** all of it.
- **From 0.2.x:** start at [Swift 6.4](#swift-64-and-the-10-dependencies).
- **From 0.3.0:** start at [API changes](#api-changes).

`CHANGELOG.md` has the same changes as tables.

## Toolchain, platforms and YAML (0.2.0)

- **Swift 6.2 or later, and OS 26 on Apple platforms.** Linux has no OS floor. 0.1.x stays on Yams for older
  toolchains. After 1.0.0 the OS floor is macOS 13, iOS 16, tvOS 16, watchOS 9 and visionOS 1 again.
- **YAML comes from [swift-yaml](https://github.com/mackoj/swift-yaml), not Yams.** `Document(yaml:)`,
  `yamlString(sortKeys:)` and `ArazzoYAML.decode`/`encode` keep their signatures. Their errors change:

  ```swift
  // 0.1.x
  catch let error as YamlError { … }
  // 1.0
  catch let error as YAML.Error { … }
  ```

- **Plain scalars follow YAML 1.2.** `yes`, `no`, `on` and `off` are strings, not booleans. Write `true` and `false`.

## Swift 6.4 and the 1.0 dependencies (0.3.0)

- **Swift 6.4 (Xcode 27).** Platform minimums are unchanged from 0.2.
- **Typed errors from parsing and resolving.**
  - `RuntimeExpression(_:)` throws `ParseError`.
  - `Condition(_:)` throws `Condition.ParseError`.
  - Resolution throws `ResolutionError`.
  - `executionOrder()` throws `DependencyCycleError`.

  An existing cast still compiles, but warns that it always succeeds:

  ```swift
  // 0.2.x
  do { _ = try Arazzo.RuntimeExpression(text) } catch let error as Arazzo.RuntimeExpression.ParseError { print(error.message) }
  // 1.0
  do { _ = try Arazzo.RuntimeExpression(text) } catch { print(error.message) }
  ```

- **swift-jsonpath 1.0.** `ArazzoKit` re-exports it. Its removed conveniences each have a one-line replacement in its
  [migration guide](https://github.com/mackoj/swift-jsonpath#migrating-from-0x).
- **swift-yaml 1.0.** If you import `YAML` yourself, its types are nested: `YAMLError` becomes `YAML.Error` and
  `YAMLDecoder` becomes `YAML.Decoder`.

## API changes

These are the changes `swift package diagnose-api-breaking-changes 0.1.3` reports, grouped by what they are for.

### Evaluation reports why it could not decide

`evaluate` on a `Criterion`, `Condition`, `Selector`, `Value` or `OutputValue`, and `RequestBody.resolvedPayload`,
throw `Arazzo.EvaluationError` only. It has three cases: `malformed`, `missingData` and `unsupported`.

**`EvaluationError` cases.** Five cases became three, two of them new. A `switch` that matched the old cases needs the
new ones:

```swift
// 0.x
catch Arazzo.EvaluationError.unsupportedQueryLanguage(let kind) { … }
catch Arazzo.EvaluationError.invalidRegularExpression(let message) { … }
catch Arazzo.EvaluationError.invalidSelector(let message) { … }
catch Arazzo.EvaluationError.missingContext { … }
catch Arazzo.EvaluationError.nullContext { … }

// 1.0
catch .unsupported(let kind) { … }
catch .malformed(let message) { … }  // regex, selector, condition or expression, or a typed criterion with no context
catch .missingData(let expression) { … }
// nullContext is gone: a context that is JSON `null` makes a regex, jsonpath or xpath criterion `false`.
```

**`Condition.EvaluationError` is removed.** It was declared but never thrown. A condition throws
`Arazzo.EvaluationError`:

```swift
// 0.x
catch let error as Arazzo.Condition.EvaluationError { … }
// 1.0
catch .missingData(let expression) { … }
```

**`Condition.value(in:)` is no longer public.** Evaluate the condition instead:

```swift
// 0.x
let passed = try condition.value(in: context) == .bool(true)
// 1.0
let passed = try condition.evaluate(in: context)
```

**Missing data is not `null` (behaviour).** Absent runtime data used to become `null` without a word. It now throws
`.missingData`. Compared with the literal `null`, absent data still counts as `null`, so `$response.body#/next == null`
keeps testing for absence. `isSatisfied` and `areSatisfied` are unchanged: any error fails the criterion.

```swift
// 0.x: false, because the missing status code compared as null
try Arazzo.Criterion.simple("$statusCode == 200").evaluate(in: Arazzo.EvaluationContext())
// 1.0: throws EvaluationError.missingData($statusCode)
```

**`RuntimeExpressionResolver.resolve(_:)` does not throw.** A custom resolver returns `nil` for data it does not have:

```swift
// 0.x
func resolve(_ expression: Arazzo.RuntimeExpression) throws -> JSONValue? {
    guard let value = values[expression.rawValue] else { throw Missing() }
    return value
}
// 1.0
func resolve(_ expression: Arazzo.RuntimeExpression) -> JSONValue? {
    values[expression.rawValue]
}
```

**`ExpressionTemplate.render(_:)` throws what its closure throws.** It used to `rethrows` an untyped error. A closure
that does not throw needs no `try`:

```swift
// 0.x
let url = try template.render { try context.resolve($0) }
// 1.0
let url = template.render { context.resolve($0) }
```

**`Arazzo.BuiltInQueries` is internal.** Compile the JSONPath with swift-jsonpath directly:

```swift
// 0.x
let path = try Arazzo.BuiltInQueries.jsonPath(text, version: version)
// 1.0
let path = try JSONPath(text, dialect: version == .draftGoessnerDispatchJSONPath00 ? .jayway : .rfc9535)
```

### Validation says where and why

Each `ValidationIssue` has a `kind` (`.invalid` or `.unsupported`) and the `workflowId` and `stepId` its path falls in.

**`ValidationIssue(severity:path:message:rule:)`.** The initializer gains `kind`, `workflowId` and `stepId`, all with
defaults, so existing calls compile unchanged. The API checker reports the old initializer as removed only because its
signature changed.

**`ValidationReporter.report(_:_:_:)` is removed.** Use the method for the severity:

```swift
// 0.x
report.report(.error, path, "Every workflow needs a summary.")
report.report(.warning, path, "Every workflow should have a summary.")
// 1.0
report.error(path, "Every workflow needs a summary.")
report.warning(path, "Every workflow should have a summary.")
report.unsupported(path, "…")  // valid, but this library does not handle it
```

**`Validator.blank` is removed.**

```swift
// 0.x
let validator = Arazzo.Validator.blank.adding(rule)
// 1.0
let validator = Arazzo.Validator(rules: [rule])
```

**New errors from validation (behaviour).** These used to be warnings or went unreported, and are now errors:
- a repeated `dependsOn` entry;
- `correlationId` on a step whose `action` is not `receive`;
- `action` or `correlationId` on a step that runs a workflow.

An `arazzo` version the library does not model is still a warning, now of kind `.unsupported`.

### One way to do each thing

**`Document(contentsOf:)` is renamed.** The old name read like Foundation's URL initializer:

```swift
// 0.x
let document = try Arazzo.Document(contentsOf: data)
// 1.0
let document = try Arazzo.Document(jsonOrYAML: data)
```

**`RuntimeExpression.isValid(_:)` is removed.** Parse the expression, and get its error for free:

```swift
// 0.x
if Arazzo.RuntimeExpression.isValid(text) { … }
// 1.0
if (try? Arazzo.RuntimeExpression(text)) != nil { … }
```

**`Components.noComponents` is removed.**

```swift
// 0.x
let components = Arazzo.Components.noComponents
// 1.0
let components = Arazzo.Components()
```

**`SpecificationVersion.supportedFeatureSets` is internal.** Ask the version:

```swift
// 0.x
let supported = Arazzo.SpecificationVersion.supportedFeatureSets.contains { $0 == (version.major, version.minor) }
// 1.0
let supported = version.isSupported
```

**`AnyCodingKey` and `JSONValue.embeddedStringValue` are internal.** They were implementation details. Declare a
`CodingKey` of your own, and to put a `JSONValue` into a string, switch over it:

```swift
// 0.x
let text = value.embeddedStringValue
// 1.0
let text: String =
    switch value {
    case .string(let string): string
    default: value.jsonString
    }
```

`ArazzoKitBuilder` has no breaking changes.
