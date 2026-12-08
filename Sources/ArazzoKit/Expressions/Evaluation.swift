import JSONPath
#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif

extension Arazzo {
    /// Supplies the values of runtime expressions while a workflow executes.
    public protocol RuntimeExpressionResolver {
        /// Returns the value of the expression, or `nil` when this context has none.
        ///
        /// `nil` means the data is absent, which evaluation reports as ``EvaluationError/missingData(_:)``; a JSON
        /// `null` is a value. Evaluation reports an expression that does not parse before calling this.
        func resolve(_ expression: RuntimeExpression) -> JSONValue?
    }

    /// Evaluates query languages for Criterion, Selector and Payload Replacement objects.
    ///
    /// JSONPath (RFC 9535 and the Goessner/Jayway draft) and JSON Pointer are built in. Provide a
    /// `QueryEvaluator` to add XPath support or to replace the built-in JSONPath engine; return
    /// `false` from ``supports(_:version:)`` for the languages it does not handle, and the built-in engine is used.
    /// An error it throws is reported as ``EvaluationError/malformed(_:)`` with its description, unless it is an
    /// ``EvaluationError``.
    public protocol QueryEvaluator {
        /// Whether this evaluator handles `kind` / `version`. Defaults to `true`.
        func supports(_ kind: ExpressionType.Kind, version: ExpressionType.Version) -> Bool

        /// Evaluates a `jsonpath` / `xpath` condition against `context`, returning pass or fail
        /// (non-empty node list, Effective Boolean Value, ...).
        func evaluateCondition(
            _ condition: String, kind: ExpressionType.Kind, version: ExpressionType.Version, context: JSONValue
        ) throws -> Bool

        /// Selects a value from `context`.
        func select(
            _ selector: String, kind: ExpressionType.Kind, version: ExpressionType.Version, context: JSONValue
        ) throws -> JSONValue?

        /// The locations a target expression selects in `document` (used for payload replacements).
        /// Defaults to ``EvaluationError/unsupported(_:)``.
        func locate(
            _ target: String, kind: ExpressionType.Kind, version: ExpressionType.Version, in document: JSONValue
        ) throws -> [NormalizedPath]
    }

    /// Why a criterion, condition, selector or value could not be evaluated.
    ///
    /// Evaluation returns `true` or `false` when it can decide, and throws one of these otherwise, so a caller tells
    /// apart a criterion that is false from one that could not be evaluated, and why.
    public enum EvaluationError: Error, Hashable, Sendable, CustomStringConvertible {
        /// The document holds something that does not parse or is incomplete: a runtime expression, condition,
        /// regular expression or selector, or a typed criterion without a `context`. The message says what.
        case malformed(String)
        /// The runtime value an expression reads is absent: no response yet, an input that was not given, a JSON
        /// Pointer that selects nothing. A JSON `null` is a value, not missing data.
        case missingData(RuntimeExpression)
        /// A query language that neither the built-in engine nor the given ``QueryEvaluator`` handles, such as XPath.
        case unsupported(ExpressionType.Kind)

        public var description: String {
            switch self {
            case .malformed(let message): message
            case .missingData(let expression): "'\(expression.rawValue)' has no value in this context."
            case .unsupported(let kind): "'\(kind.rawValue)' expressions need a QueryEvaluator that supports them."
            }
        }
    }
}

extension Arazzo.QueryEvaluator {
    public func supports(_ kind: Arazzo.ExpressionType.Kind, version: Arazzo.ExpressionType.Version) -> Bool { true }

    public func locate(
        _ target: String, kind: Arazzo.ExpressionType.Kind, version: Arazzo.ExpressionType.Version,
        in document: JSONValue
    ) throws -> [NormalizedPath] {
        throw Arazzo.EvaluationError.unsupported(kind)
    }
}

extension Arazzo.RuntimeExpressionResolver {
    /// The value of `expression`, or the reason it has none.
    func value(of expression: Arazzo.RuntimeExpression) throws(Arazzo.EvaluationError) -> JSONValue {
        if let error = expression.parseError { throw .malformed(error.description) }
        guard let value = resolve(expression) else { throw .missingData(expression) }
        return value
    }

    /// `template` with every embedded expression replaced by its value.
    func render(_ template: String) throws(Arazzo.EvaluationError) -> String {
        let template = Arazzo.ExpressionTemplate(template)
        if let invalid = template.invalidExpressions.first { throw .malformed(invalid.error.description) }
        return try template.render { (expression) throws(Arazzo.EvaluationError) in try value(of: expression) }
    }
}

extension Arazzo {
    /// The query languages ArazzoKit evaluates itself: JSONPath and JSON Pointer.
    enum BuiltInQueries {
        /// The JSONPath dialect used for an Expression Type version: `rfc9535` (the default) uses
        /// RFC 9535; `draft-goessner-dispatch-jsonpath-00` uses the Goessner-derived Jayway dialect.
        static func dialect(for version: ExpressionType.Version) -> JSONPath.Dialect {
            version == .draftGoessnerDispatchJSONPath00 ? .jayway : .rfc9535
        }

        /// Compiles a JSONPath expression for an Expression Type version.
        static func jsonPath(_ expression: String, version: ExpressionType.Version) throws(EvaluationError) -> JSONPath
        {
            do {
                return try JSONPath(expression, dialect: dialect(for: version))
            } catch {
                throw .malformed("Invalid JSONPath '\(expression)': \(error)")
            }
        }

        static func jsonPointer(_ pointer: String) throws(EvaluationError) -> JSONPointer {
            do {
                return try JSONPointer(pointer)
            } catch {
                throw .malformed("Invalid JSON Pointer '\(pointer)': \(error)")
            }
        }

        static func values(of path: JSONPath, in value: JSONValue) throws(EvaluationError) -> [JSONValue] {
            do {
                return try path.values(in: structured(value))
            } catch {
                throw .malformed("\(error)")
            }
        }

        /// Structured data stored as JSON text (e.g. an unparsed response body) is parsed first.
        static func structured(_ value: JSONValue) -> JSONValue {
            guard case .string(let text) = value,
                let first = text.first(where: { !$0.isWhitespace }), first == "{" || first == "[",
                let parsed = try? JSONValue(parsing: text)
            else { return value }
            return parsed
        }

        static func evaluateCondition(
            _ condition: String, kind: ExpressionType.Kind, version: ExpressionType.Version, context: JSONValue
        ) throws(EvaluationError) -> Bool {
            guard kind == .jsonPath else { throw .unsupported(kind) }
            return try !values(of: jsonPath(condition, version: version), in: context).isEmpty
        }

        static func select(
            _ selector: String, kind: ExpressionType.Kind, version: ExpressionType.Version, context: JSONValue
        ) throws(EvaluationError) -> JSONValue? {
            switch kind {
            case .jsonPointer:
                return try jsonPointer(selector).resolve(in: structured(context))
            case .jsonPath:
                let values = try values(of: jsonPath(selector, version: version), in: context)
                switch values.count {
                case 0: return nil
                case 1: return values[0]
                default: return .array(values)
                }
            case .xPath:
                throw .unsupported(kind)
            }
        }

        static func locate(
            _ target: String, kind: ExpressionType.Kind, version: ExpressionType.Version, in document: JSONValue
        ) throws(EvaluationError) -> [NormalizedPath] {
            switch kind {
            case .jsonPath:
                do {
                    return try jsonPath(target, version: version).paths(in: document)
                } catch {
                    throw .malformed("\(error)")
                }
            case .jsonPointer, .xPath:
                throw .unsupported(kind)
            }
        }

        /// Runs `body`, a call into a caller's ``QueryEvaluator``, reporting its errors as ``EvaluationError``.
        static func custom<T>(_ body: () throws -> T) throws(EvaluationError) -> T {
            do {
                return try body()
            } catch let error as EvaluationError {
                throw error
            } catch {
                throw .malformed("\(error)")
            }
        }
    }
}

// MARK: - Criterion evaluation

extension Arazzo.Criterion {
    /// Evaluates the criterion.
    ///
    /// Returns whether it passes when it can be evaluated. Per the specification an evaluation error means the
    /// criterion *fails*: use ``isSatisfied(in:queryEvaluator:)`` for that, and this method to tell why.
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only (typed throws, SE-0413): `.malformed` for a condition, regex or
    ///   path that does not parse or a typed criterion without a `context`, `.missingData` for an absent runtime
    ///   value, `.unsupported` for a query language nothing here evaluates (XPath without a ``Arazzo/QueryEvaluator``).
    ///   A `context` that is JSON `null` makes a `regex`, `jsonpath` or `xpath` criterion `false`.
    public func evaluate(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) throws(Arazzo.EvaluationError) -> Bool {
        switch effectiveType {
        case .simple:
            let parsed: Arazzo.Condition
            do {
                parsed = try Arazzo.Condition(condition)
            } catch {
                throw .malformed(error.description)
            }
            return try parsed.evaluate(in: resolver)
        case .regex:
            guard let context else { throw .malformed("A regex criterion needs a context.") }
            let value = try resolver.value(of: context)
            guard !value.isNull else { return false }
            let pattern = try resolver.render(condition)
            do {
                return try Regex(pattern).firstMatch(in: value.embeddedStringValue) != nil
            } catch {
                throw .malformed("Invalid regular expression '\(pattern)': \(error)")
            }
        case .jsonPath, .xPath, .expressionType:
            let (kind, version): (Arazzo.ExpressionType.Kind, Arazzo.ExpressionType.Version) =
                switch effectiveType {
                case .jsonPath: (.jsonPath, .rfc9535)
                case .xPath: (.xPath, .xpath31)
                case .expressionType(let type): (type.kind, type.version)
                default: (.jsonPath, .rfc9535)
                }
            guard let context else { throw .malformed("A \(kind.rawValue) criterion needs a context.") }
            let value = try resolver.value(of: context)
            guard !value.isNull else { return false }
            let rendered = try resolver.render(condition)
            if let queryEvaluator, queryEvaluator.supports(kind, version: version) {
                return try Arazzo.BuiltInQueries.custom {
                    try queryEvaluator.evaluateCondition(rendered, kind: kind, version: version, context: value)
                }
            }
            return try Arazzo.BuiltInQueries.evaluateCondition(rendered, kind: kind, version: version, context: value)
        }
    }

    /// `true` when the criterion passes; any evaluation error counts as a failure, as the specification says.
    public func isSatisfied(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) -> Bool {
        (try? evaluate(in: resolver, queryEvaluator: queryEvaluator)) ?? false
    }
}

extension Array where Element == Arazzo.Criterion {
    /// All criteria must pass (logical AND). An empty list passes.
    public func areSatisfied(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) -> Bool {
        allSatisfy { $0.isSatisfied(in: resolver, queryEvaluator: queryEvaluator) }
    }
}

// MARK: - Selector & value evaluation

extension Arazzo.Selector {
    /// Applies the selector to its context. JSONPath and JSON Pointer are built in; XPath needs a
    /// ``Arazzo/QueryEvaluator``. A JSONPath selecting several nodes yields an array of their values, and a selector
    /// that selects nothing yields `nil`.
    ///
    /// Embedded `{$...}` expressions in a JSONPath or XPath selector are substituted before it is
    /// compiled, as in a criterion's condition: a string is inserted as its text, so quote it
    /// (`$[?@.lang == '{$inputs.lang}'].id`). A JSON Pointer is used as written.
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only: `.missingData` when the context or an embedded expression has no
    ///   value, `.malformed` for a selector that does not parse, `.unsupported` for XPath without an evaluator.
    public func evaluate(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) throws(Arazzo.EvaluationError) -> JSONValue? {
        let contextValue = try resolver.value(of: context)
        switch type.kind {
        case .jsonPointer:
            return try Arazzo.BuiltInQueries.jsonPointer(selector).resolve(in: contextValue)
        case let kind:
            let version = type.effectiveVersion
            let rendered = try resolver.render(selector)
            if let queryEvaluator, queryEvaluator.supports(kind, version: version) {
                return try Arazzo.BuiltInQueries.custom {
                    try queryEvaluator.select(rendered, kind: kind, version: version, context: contextValue)
                }
            }
            return try Arazzo.BuiltInQueries.select(rendered, kind: kind, version: version, context: contextValue)
        }
    }
}

extension Arazzo.Value {
    /// Computes the concrete value: expressions are resolved, selectors applied, and literal
    /// strings have their embedded `{$...}` expressions substituted. Nested literals are walked.
    /// A selector that selects nothing gives `null`.
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only, `.missingData` when an expression has no value.
    public func evaluate(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) throws(Arazzo.EvaluationError) -> JSONValue {
        switch self {
        case .expression(let expression):
            return try resolver.value(of: expression)
        case .selector(let selector):
            return try selector.evaluate(in: resolver, queryEvaluator: queryEvaluator) ?? .null
        case .literal(let json):
            return try Self.evaluateLiteral(json, in: resolver, queryEvaluator: queryEvaluator)
        }
    }

    static func evaluateLiteral(
        _ json: JSONValue,
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)?
    ) throws(Arazzo.EvaluationError) -> JSONValue {
        switch json {
        case .string(let string):
            let template = Arazzo.ExpressionTemplate(string)
            guard template.hasExpressions else { return json }
            // A string that is exactly one embedded expression keeps the value's type.
            if template.segments.count == 1, case .expression(let e) = template.segments[0] {
                return try resolver.value(of: e)
            }
            return .string(try resolver.render(string))
        case .array(let values):
            var result: [JSONValue] = []
            for value in values {
                result.append(
                    try Arazzo.Value(interpreting: value).evaluate(in: resolver, queryEvaluator: queryEvaluator))
            }
            return .array(result)
        case .object(let object):
            var result = object
            for (key, value) in object {
                result[key] = try Arazzo.Value(interpreting: value).evaluate(
                    in: resolver, queryEvaluator: queryEvaluator)
            }
            return .object(result)
        default:
            return json
        }
    }
}

extension Arazzo.OutputValue {
    /// The output's value: its expression resolved, or its selector applied (`null` when it selects nothing).
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only, `.missingData` when the expression or context has no value.
    public func evaluate(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) throws(Arazzo.EvaluationError) -> JSONValue {
        switch self {
        case .expression(let e): try resolver.value(of: e)
        case .selector(let s): try s.evaluate(in: resolver, queryEvaluator: queryEvaluator) ?? .null
        }
    }
}

// MARK: - A ready-made context

extension Arazzo {
    /// A simple, value-based ``RuntimeExpressionResolver`` holding the state of a running workflow.
    ///
    /// ```swift
    /// var context = Arazzo.EvaluationContext()
    /// context.statusCode = 200
    /// context.response = .init(headers: ["Content-Type": "application/json"], body: ["id": 42])
    /// try Arazzo.Condition("$statusCode == 200 && $response.body#/id == 42").evaluate(in: context) // true
    /// ```
    public struct EvaluationContext: RuntimeExpressionResolver, Sendable {
        /// A request, response or AsyncAPI message.
        public struct Message: Sendable, Hashable {
            /// Header names are matched case-insensitively.
            public var headers: [String: String]
            public var query: [String: String]
            public var path: [String: String]
            /// The parsed body (JSON) or the raw text (XML, plain text) as `.string`.
            public var body: JSONValue?

            public init(
                headers: [String: String] = [:], query: [String: String] = [:], path: [String: String] = [:],
                body: JSONValue? = nil
            ) {
                self.headers = headers
                self.query = query
                self.path = path
                self.body = body
            }

            public func header(_ name: String) -> String? {
                if let value = headers[name] { return value }
                let lowercased = name.lowercased()
                return headers.first { $0.key.lowercased() == lowercased }?.value
            }
        }

        public var url: String?
        public var method: String?
        public var statusCode: Int?
        public var request: Message?
        public var response: Message?
        /// The AsyncAPI message (`$message.header...`, `$message.payload...`).
        public var message: Message?
        /// Inputs of the current workflow.
        public var inputs: JSONValue
        /// Outputs of the current workflow (`$outputs.<name>`).
        public var outputs: [String: JSONValue]
        /// Outputs of completed steps, keyed by `stepId`.
        public var stepOutputs: [String: [String: JSONValue]]
        /// Inputs of workflows, keyed by `workflowId`.
        public var workflowInputs: [String: JSONValue]
        /// Outputs of workflows, keyed by `workflowId`.
        public var workflowOutputs: [String: [String: JSONValue]]
        /// The description being executed (for `$self`, `$sourceDescriptions` and `$components`).
        public var document: Document?

        public init(
            url: String? = nil,
            method: String? = nil,
            statusCode: Int? = nil,
            request: Message? = nil,
            response: Message? = nil,
            message: Message? = nil,
            inputs: JSONValue = .object([:]),
            outputs: [String: JSONValue] = [:],
            stepOutputs: [String: [String: JSONValue]] = [:],
            workflowInputs: [String: JSONValue] = [:],
            workflowOutputs: [String: [String: JSONValue]] = [:],
            document: Document? = nil
        ) {
            self.url = url
            self.method = method
            self.statusCode = statusCode
            self.request = request
            self.response = response
            self.message = message
            self.inputs = inputs
            self.outputs = outputs
            self.stepOutputs = stepOutputs
            self.workflowInputs = workflowInputs
            self.workflowOutputs = workflowOutputs
            self.document = document
        }

        /// The value of `expression` in this context, or `nil` when the context holds none.
        public func resolve(_ expression: RuntimeExpression) -> JSONValue? {
            switch expression.kind {
            case .invalid: return nil
            case .url: return url.map(JSONValue.string)
            case .method: return method.map(JSONValue.string)
            case .statusCode: return statusCode.map(JSONValue.integer)
            case .self: return document?.selfURI.map(JSONValue.string)
            case .request(let source): return Self.resolve(source, in: request)
            case .response(let source): return Self.resolve(source, in: response)
            case .message(let source): return Self.resolve(source, in: message)
            case .inputs(let name, let pointer):
                return Self.lookup(name, in: inputs, pointer: pointer)
            case .outputs(let name, let pointer):
                return Self.lookup(
                    name, in: .object(OrderedDictionary(outputs.map { ($0.key, $0.value) })), pointer: pointer)
            case .steps(let stepId, let name, let pointer):
                guard let outputs = stepOutputs[stepId] else { return nil }
                return Self.lookup(
                    name, in: .object(OrderedDictionary(outputs.map { ($0.key, $0.value) })), pointer: pointer)
            case .workflows(let workflowId, let field, let name, let pointer):
                switch field {
                case .inputs:
                    guard let inputs = workflowInputs[workflowId] else { return nil }
                    return Self.lookup(name, in: inputs, pointer: pointer)
                case .outputs:
                    guard let outputs = workflowOutputs[workflowId] else { return nil }
                    return Self.lookup(
                        name, in: .object(OrderedDictionary(outputs.map { ($0.key, $0.value) })), pointer: pointer)
                }
            case .sourceDescriptions(let name, let reference):
                guard let source = document?.sourceDescription(named: name) else { return nil }
                switch reference {
                case "name": return .string(source.name)
                case "url": return .string(source.url)
                case "type": return source.type.map { .string($0.rawValue) }
                default: return nil
                }
            case .components(let type, let name):
                guard let components = document?.components else { return nil }
                let encodable: (any Encodable)? =
                    switch type {
                    case .parameters: components.parameters[name]
                    case .successActions: components.successActions[name]
                    case .failureActions: components.failureActions[name]
                    }
                guard let encodable, let data = try? JSONEncoder().encode(encodable) else { return nil }
                return try? JSONDecoder().decode(JSONValue.self, from: data)
            }
        }

        static func resolve(_ source: RuntimeExpression.Source, in message: Message?) -> JSONValue? {
            guard let message else { return nil }
            switch source {
            case .header(let name): return message.header(name).map(JSONValue.string)
            case .query(let name): return message.query[name].map(JSONValue.string)
            case .path(let name): return message.path[name].map(JSONValue.string)
            case .body(let pointer), .payload(let pointer):
                guard let body = message.body else { return nil }
                guard let pointer else { return body }
                return pointer.resolve(in: body)
            }
        }

        /// Exact key first, then (for names containing dots) a nested property path.
        static func lookup(_ name: String, in container: JSONValue, pointer: JSONPointer?) -> JSONValue? {
            var value = container[name]
            if value == nil, name.contains(".") {
                var current: JSONValue? = container
                for part in name.split(separator: ".") { current = current?[String(part)] }
                value = current
            }
            guard let value else { return nil }
            guard let pointer else { return value }
            return pointer.resolve(in: value)
        }
    }
}

// MARK: - Request bodies

extension Arazzo.RequestBody {
    /// The payload to send: runtime expressions, Selector Objects and embedded `{$...}` expressions
    /// are evaluated, then each Payload Replacement is applied in order.
    ///
    /// JSON Pointer and JSONPath replacement targets are built in (a JSONPath target replaces every
    /// node it selects); XPath targets need a ``Arazzo/QueryEvaluator`` implementing `locate`.
    /// A JSON payload written as a string template is parsed before replacements are applied.
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only: `.missingData` when an expression has no value, `.malformed` for
    ///   a target that does not parse or cannot be set, `.unsupported` for an XPath target without an evaluator.
    public func resolvedPayload(
        in resolver: some Arazzo.RuntimeExpressionResolver,
        queryEvaluator: (any Arazzo.QueryEvaluator)? = nil
    ) throws(Arazzo.EvaluationError) -> JSONValue? {
        guard let payload else { return nil }
        var document = try Arazzo.Value.evaluateLiteral(payload, in: resolver, queryEvaluator: queryEvaluator)
        guard !replacements.isEmpty else { return document }
        if isJSON, case .string = document {
            document = Arazzo.BuiltInQueries.structured(document)
        }
        for replacement in replacements {
            let value = try replacement.value.evaluate(in: resolver, queryEvaluator: queryEvaluator)
            let kind = replacement.effectiveTargetKind(in: self)
            let version = replacement.targetSelectorType?.effectiveVersion ?? kind.defaultVersion
            let locations: [NormalizedPath]
            if let queryEvaluator, queryEvaluator.supports(kind, version: version), kind != .jsonPointer {
                locations = try Arazzo.BuiltInQueries.custom {
                    try queryEvaluator.locate(replacement.target, kind: kind, version: version, in: document)
                }
            } else if kind == .jsonPointer {
                let pointer = try Arazzo.BuiltInQueries.jsonPointer(replacement.target)
                do {
                    try document.set(value, at: pointer)
                } catch {
                    throw .malformed("Cannot replace '\(replacement.target)': \(error)")
                }
                continue
            } else {
                locations = try Arazzo.BuiltInQueries.locate(
                    replacement.target, kind: kind, version: version, in: document)
            }
            for location in locations {
                do {
                    try document.set(value, at: location)
                } catch {
                    throw .malformed("Cannot replace '\(replacement.target)': \(error)")
                }
            }
        }
        return document
    }
}
