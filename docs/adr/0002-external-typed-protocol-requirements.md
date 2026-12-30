# 2. External typed-throwing protocol requirements

- Status: accepted
- Supersedes: decision 2 of [ADR 0001](0001-typed-errors-and-evaluation-outcomes.md) only for external protocol requirements

## Context

Swift Serialization 0.1.0 requires `JSONSerializable` and `JSONDeserializable` conformances to throw its typed
`SerializationError` and `DeserializationError`. These protocol witnesses cannot use untyped throws.

## Decision

Conformances to external protocols use the signatures those protocols require, including typed throws. Other functions
whose errors originate outside this library continue to use untyped throws as in ADR 0001.

## Consequences

The opt-in JSON adapter maps errors from the Codable bridge to Swift Serialization's error types; it keeps the
decoding path where available. Its convenience entry points remain untyped and document the external errors.
