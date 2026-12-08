# 1. Typed errors, and evaluation outcomes as errors

- Status: accepted
- Date: 2026-12-08
- Issues: #25, #26, #27, #42

## Context

Before 1.0, parsers threw their own `ParseError` with typed throws (SE-0413), but evaluation threw untyped errors from
two types (`Arazzo.EvaluationError` and an unused `Condition.EvaluationError`), and turned absent runtime data into
`null` without saying so. A caller could not tell a criterion that is false from one that could not be evaluated, nor
why. 1.0 freezes the API, so the rule for errors has to be settled once.

## Decision

1. **A function whose errors all come from this library throws one typed error**: `throws(RuntimeExpression.ParseError)`,
   `throws(Condition.ParseError)`, `throws(ResolutionError)`, `throws(DependencyCycleError)`,
   `throws(ValidationError)` and `throws(EvaluationError)`. Its doc comment names the type and when each case occurs.
2. **A function whose errors come from outside stays untyped**, and says where they come from: decoding and encoding
   (`Decoder`, `Encoder`, swift-yaml) and the `QueryEvaluator` requirements, which run the caller's code. Evaluation
   wraps a `QueryEvaluator`'s error as `EvaluationError.malformed`, so evaluation itself stays typed.
3. **Evaluation returns a value when it can decide, and throws `EvaluationError` when it cannot**, with three cases:
   `malformed` (the document holds something that does not parse), `missingData` (a runtime value is absent) and
   `unsupported` (a query language nothing here evaluates). `false` is a result, not an error.
4. **Absent data is not `null`.** An expression with no value throws `missingData`; a JSON `null` is a value. A
   comparison with the literal `null` treats absent data as `null`, because that is how a condition tests for absence.
5. **Validation returns diagnostics; it does not throw.** `validate()` reports every issue in one pass, each with a
   `kind` (`invalid` or `unsupported`) and its location. `validateOrThrow` is the one throwing form, for callers that
   want to stop at a threshold.
6. **The specification's rule stays available**: `isSatisfied` and `areSatisfied` count any error as a failure.

## Consequences

- `catch` binds the error without a cast, and `switch` over it is exhaustive. Adding a case to a public error enum is
  a breaking change, so a new failure fits an existing case, or waits for a major version.
- A custom `RuntimeExpressionResolver` returns `nil` for absent data instead of throwing.
- A runner decides what missing data means for it (wait, skip, fail) instead of reading `false`.
- New APIs follow points 1 and 2; a departure needs a superseding ADR.
