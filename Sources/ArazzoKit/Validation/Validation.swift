import JSONPath
extension Arazzo {
    /// A problem found while validating an Arazzo Description.
    ///
    /// ``path`` locates the field, ``workflowId`` and ``stepId`` name the workflow and step it belongs to, and
    /// ``kind`` says whether the document breaks the specification or uses something this library does not handle.
    /// ``message`` is for people: match on ``rule``, ``kind``, ``severity`` and ``path`` instead.
    public struct ValidationIssue: Error, Hashable, Sendable, CustomStringConvertible {
        public enum Severity: String, Hashable, Sendable, Comparable {
            /// Violates a MUST / REQUIRED rule of the specification.
            case error
            /// Violates a SHOULD / RECOMMENDED rule, or is likely a mistake.
            case warning

            public static func < (lhs: Self, rhs: Self) -> Bool { lhs == .warning && rhs == .error }
        }

        /// Whether the issue is a defect of the document or a limit of this library.
        public enum Kind: String, Hashable, Sendable {
            /// The document breaks a rule of the specification, or likely holds a mistake.
            case invalid
            /// The document is valid, but this library does not fully handle what it uses (for example an `arazzo`
            /// version it does not model).
            case unsupported
        }

        public let severity: Severity
        public let kind: Kind
        /// A JSON Pointer to the offending location, e.g. `/workflows/0/steps/2/parameters/1`.
        public let path: String
        /// The `workflowId` of the workflow ``path`` points into, if any.
        public let workflowId: String?
        /// The `stepId` of the step ``path`` points into, if any.
        public let stepId: String?
        public let message: String
        /// The identifier of the rule that produced the issue.
        public let rule: String

        public init(
            severity: Severity, kind: Kind = .invalid, path: String, workflowId: String? = nil,
            stepId: String? = nil, message: String, rule: String
        ) {
            self.severity = severity
            self.kind = kind
            self.path = path
            self.workflowId = workflowId
            self.stepId = stepId
            self.message = message
            self.rule = rule
        }

        public var description: String {
            "[\(severity.rawValue)] \(path.isEmpty ? "/" : path): \(message) (\(rule))"
        }

        /// The issue with ``workflowId`` and ``stepId`` read from `document` at ``path``.
        func locating(in document: Document) -> Self {
            let tokens = Array(path.split(separator: "/", omittingEmptySubsequences: false).dropFirst())
            func index(after name: String, at position: Int) -> Int? {
                guard tokens.count > position + 1, tokens[position] == name else { return nil }
                return Int(tokens[position + 1])
            }
            guard let w = index(after: "workflows", at: 0), document.workflows.indices.contains(w) else { return self }
            let workflow = document.workflows[w]
            let stepId = index(after: "steps", at: 2).flatMap { workflow.steps.indices.contains($0) ? $0 : nil }
                .map { workflow.steps[$0].stepId }
            return Self(
                severity: severity, kind: kind, path: path, workflowId: workflow.workflowId, stepId: stepId,
                message: message, rule: rule)
        }
    }

    /// Thrown by ``Document/validateOrThrow(using:failingOn:)`` when errors are found.
    public struct ValidationError: Error, Sendable, CustomStringConvertible {
        public let issues: [ValidationIssue]
        public var description: String {
            "The Arazzo Description is invalid:\n" + issues.map { "  - \($0)" }.joined(separator: "\n")
        }
    }

    /// A single validation rule. Create custom ones to enforce house style:
    /// ```swift
    /// let summaries = Arazzo.ValidationRule("workflow-summary") { document, report in
    ///     for (index, workflow) in document.workflows.enumerated() where workflow.summary == nil {
    ///         report.warning("/workflows/\(index)", "Every workflow should have a summary.")
    ///     }
    /// }
    /// let issues = document.validate(using: .default.adding(summaries))
    /// ```
    public struct ValidationRule: Sendable {
        public let name: String
        let check: @Sendable (Document, inout ValidationReporter) -> Void

        public init(_ name: String, check: @escaping @Sendable (Document, inout ValidationReporter) -> Void) {
            self.name = name
            self.check = check
        }
    }

    /// Collects issues for a rule.
    public struct ValidationReporter {
        let rule: String
        public private(set) var issues: [ValidationIssue] = []

        init(rule: String) { self.rule = rule }

        /// Reports a document that breaks a MUST rule.
        public mutating func error(_ path: String, _ message: String) {
            issues.append(.init(severity: .error, path: path, message: message, rule: rule))
        }

        /// Reports a document that breaks a SHOULD rule or likely holds a mistake.
        public mutating func warning(_ path: String, _ message: String) {
            issues.append(.init(severity: .warning, path: path, message: message, rule: rule))
        }

        /// Reports a valid document that uses something this library does not fully handle, as a warning.
        public mutating func unsupported(_ path: String, _ message: String) {
            issues.append(.init(severity: .warning, kind: .unsupported, path: path, message: message, rule: rule))
        }
    }

    /// A set of validation rules.
    public struct Validator: Sendable {
        public var rules: [ValidationRule]

        public init(rules: [ValidationRule]) {
            self.rules = rules
        }

        /// Every built-in rule (MUST rules as errors, SHOULD rules as warnings).
        public static let `default` = Validator(rules: BuiltInRules.all)

        public func adding(_ rule: ValidationRule) -> Validator {
            Validator(rules: rules + [rule])
        }

        public func removing(_ ruleNames: String...) -> Validator {
            Validator(rules: rules.filter { !ruleNames.contains($0.name) })
        }

        /// Runs every rule and returns all their issues, in rule order.
        public func validate(_ document: Document) -> [ValidationIssue] {
            rules.flatMap { rule in
                var reporter = ValidationReporter(rule: rule.name)
                rule.check(document, &reporter)
                return reporter.issues.map { $0.locating(in: document) }
            }
        }
    }
}

extension Arazzo.Document {
    /// Validates the description against the specification rules that the type system cannot express.
    public func validate(using validator: Arazzo.Validator = .default) -> [Arazzo.ValidationIssue] {
        validator.validate(self)
    }

    /// Validates the description, and throws if it finds issues of at least `severity`.
    ///
    /// - Throws: ``Arazzo/ValidationError`` only (typed throws, SE-0413), holding those issues.
    public func validateOrThrow(
        using validator: Arazzo.Validator = .default, failingOn severity: Arazzo.ValidationIssue.Severity = .error
    ) throws(Arazzo.ValidationError) {
        let issues = validate(using: validator).filter { $0.severity >= severity }
        if !issues.isEmpty { throw Arazzo.ValidationError(issues: issues) }
    }
}
