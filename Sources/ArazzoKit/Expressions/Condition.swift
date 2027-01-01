import JSONPath
extension Arazzo {
    /// A parsed `simple` condition, e.g. `$statusCode == 200 && $response.body#/items/0 != null`.
    ///
    /// Grammar (lowest to highest precedence):
    /// ```
    /// or         = and *( "||" and )
    /// and        = comparison *( "&&" comparison )
    /// comparison = unary [ ( "==" / "!=" / "<" / "<=" / ">" / ">=" ) unary ]
    /// unary      = "!" unary / primary
    /// primary    = literal / runtime-expression *accessor / "(" or ")"
    /// accessor   = "[" ( integer / 'string' ) "]" / "." name
    /// literal    = true / false / null / number / 'single-quoted string'   ; '' escapes a quote
    /// ```
    public indirect enum Condition: Hashable, Sendable, CustomStringConvertible {
        public enum Accessor: Hashable, Sendable {
            case index(Int)
            case property(String)
        }

        public enum BinaryOperator: String, Hashable, Sendable {
            case equal = "=="
            case notEqual = "!="
            case less = "<"
            case lessOrEqual = "<="
            case greater = ">"
            case greaterOrEqual = ">="
            case and = "&&"
            case or = "||"
        }

        case literal(JSONValue)
        case expression(RuntimeExpression, accessors: [Accessor])
        case not(Condition)
        case binary(Condition, BinaryOperator, Condition)

        public struct ParseError: Error, Hashable, Sendable, CustomStringConvertible {
            public let condition: String
            public let message: String
            public var description: String { "Invalid condition '\(condition)': \(message)" }
        }

        /// Parses a simple condition.
        ///
        /// - Throws: ``ParseError`` only (typed throws, SE-0413), so `catch` binds it without a cast.
        public init(_ string: String) throws(ParseError) {
            var parser = try ConditionParser(string)
            self = try parser.parseCondition()
        }

        /// The runtime expressions the condition reads.
        public var runtimeExpressions: [RuntimeExpression] {
            switch self {
            case .literal: []
            case .expression(let e, _): [e]
            case .not(let c): c.runtimeExpressions
            case .binary(let l, _, let r): l.runtimeExpressions + r.runtimeExpressions
            }
        }

        public var description: String {
            switch self {
            case .literal(.string(let s)): "'" + s.replacingAll("'", with: "''") + "'"
            case .literal(let v): v.jsonString
            case .expression(let e, let accessors):
                e.rawValue
                    + accessors.map {
                        switch $0 {
                        case .index(let i): "[\(i)]"
                        case .property(let p): ".\(p)"
                        }
                    }.joined()
            case .not(let c): "!(\(c))"
            case .binary(let l, let op, let r): "(\(l) \(op.rawValue) \(r))"
            }
        }
    }
}

// MARK: - Evaluation

extension Arazzo.Condition {
    /// The condition's value. An operand that reads absent runtime data throws
    /// ``Arazzo/EvaluationError/missingData(_:)``, except where it is compared with the literal `null`, which is how a
    /// condition tests for absence: there it counts as `null`.
    func value(in resolver: some Arazzo.RuntimeExpressionResolver) throws(Arazzo.EvaluationError) -> JSONValue {
        switch self {
        case .literal(let value):
            return value
        case .expression(let expression, _):
            guard let value = try operand(in: resolver) else { throw .missingData(expression) }
            return value
        case .not(let condition):
            return .bool(!(try condition.value(in: resolver).isTruthyCondition))
        case .binary(let lhs, let op, let rhs):
            switch op {
            case .and:
                guard try lhs.value(in: resolver).isTruthyCondition else { return false }
                return .bool(try rhs.value(in: resolver).isTruthyCondition)
            case .or:
                if try lhs.value(in: resolver).isTruthyCondition { return true }
                return .bool(try rhs.value(in: resolver).isTruthyCondition)
            default:
                let comparesWithNull = (op == .equal || op == .notEqual) && (lhs.isNullLiteral || rhs.isNullLiteral)
                let left = comparesWithNull ? try lhs.operand(in: resolver) ?? .null : try lhs.value(in: resolver)
                let right = comparesWithNull ? try rhs.operand(in: resolver) ?? .null : try rhs.value(in: resolver)
                return .bool(Self.compare(left, op, right))
            }
        }
    }

    /// The value of an operand, or `nil` when it is a runtime expression whose data is absent.
    private func operand(
        in resolver: some Arazzo.RuntimeExpressionResolver
    ) throws(Arazzo.EvaluationError)
        -> JSONValue?
    {
        guard case .expression(let expression, let accessors) = self else { return try value(in: resolver) }
        if let error = expression.parseError { throw .malformed(error.description) }
        var value = resolver.resolve(expression)
        for accessor in accessors {
            switch accessor {
            case .index(let index): value = value?[index]
            case .property(let name): value = value?[name]
            }
        }
        return value
    }

    private var isNullLiteral: Bool {
        if case .literal(.null) = self { true } else { false }
    }

    /// Evaluates the condition: passes only when it evaluates to `true`.
    ///
    /// - Throws: ``Arazzo/EvaluationError`` only (typed throws, SE-0413): `.missingData` when an operand reads
    ///   absent runtime data (compared with `null`, absent data counts as `null` instead), `.malformed` for an
    ///   expression that does not parse.
    public func evaluate(in resolver: some Arazzo.RuntimeExpressionResolver) throws(Arazzo.EvaluationError) -> Bool {
        try value(in: resolver).isTruthyCondition
    }

    /// Comparison semantics from the specification:
    /// string comparisons are case-insensitive, numeric strings are coerced for numeric operators,
    /// and `null` only equals itself.
    static func compare(_ lhs: JSONValue, _ op: BinaryOperator, _ rhs: JSONValue) -> Bool {
        if lhs.isNull || rhs.isNull {
            switch op {
            case .equal: return lhs.isNull && rhs.isNull
            case .notEqual: return !(lhs.isNull && rhs.isNull)
            default: return false
            }
        }
        // Numeric comparison: numbers compare numerically, and numeric strings are coerced when the
        // other side is a number – or, for ordering operators, when both sides are numeric strings
        // (headers, query and path values are always strings).
        let isOrdering = op == .less || op == .lessOrEqual || op == .greater || op == .greaterOrEqual
        if lhs.doubleValue != nil || rhs.doubleValue != nil || isOrdering,
            let l = lhs.numericValueForComparison, let r = rhs.numericValueForComparison
        {
            switch (lhs.exactInteger, rhs.exactInteger) {
            case (.integer(let a)?, .integer(let b)?): return compareIntegers(a, op, b)
            case (.integer(let a)?, .unsignedInteger(let b)?): return compareIntegers(a, op, b)
            case (.unsignedInteger(let a)?, .integer(let b)?): return compareIntegers(a, op, b)
            case (.unsignedInteger(let a)?, .unsignedInteger(let b)?): return compareIntegers(a, op, b)
            default: break
            }
            switch op {
            case .equal: return l == r
            case .notEqual: return l != r
            case .less: return l < r
            case .lessOrEqual: return l <= r
            case .greater: return l > r
            case .greaterOrEqual: return l >= r
            case .and, .or: return false
            }
        }
        switch (lhs, rhs) {
        case (.string(let l), .string(let r)):
            let a = l.lowercased()
            let b = r.lowercased()
            switch op {
            case .equal: return a == b
            case .notEqual: return a != b
            case .less: return a < b
            case .lessOrEqual: return a <= b
            case .greater: return a > b
            case .greaterOrEqual: return a >= b
            case .and, .or: return false
            }
        case (.bool(let l), .bool(let r)):
            switch op {
            case .equal: return l == r
            case .notEqual: return l != r
            default: return false
            }
        default:
            switch op {
            case .equal: return lhs == rhs
            case .notEqual: return lhs != rhs
            default: return false
            }
        }
    }

    private static func compareIntegers(_ a: some BinaryInteger, _ op: BinaryOperator, _ b: some BinaryInteger) -> Bool
    {
        switch op {
        case .equal: a == b
        case .notEqual: a != b
        case .less: a < b
        case .lessOrEqual: a <= b
        case .greater: a > b
        case .greaterOrEqual: a >= b
        case .and, .or: false
        }
    }
}

extension JSONValue {
    /// Truthiness for conditions: only `true` passes.
    var isTruthyCondition: Bool { boolValue == true }

    var numericValueForComparison: Double? {
        switch self {
        case .integer, .unsignedInteger, .number: doubleValue
        case .string(let s): Self.numericLiteral(s)?.doubleValue
        default: nil
        }
    }

    /// An integer value (also for integral numeric strings), for exact comparisons.
    var exactInteger: JSONValue? {
        switch self {
        case .integer, .unsignedInteger:
            return self
        case .string(let s):
            return Self.numericLiteral(s)?.exactInteger
        default:
            return nil
        }
    }

    /// Parses a string as a JSON number (`-12`, `3.5`, `1e3`); hex, `nan`, `inf` and the like are rejected.
    static func numericLiteral(_ text: String) -> JSONValue? {
        let trimmed = text.trimmingWhitespace()
        guard let first = trimmed.unicodeScalars.first, first == "-" || ("0"..."9").contains(first),
            let value = try? JSONValue(parsing: trimmed)
        else { return nil }
        switch value {
        case .integer, .unsignedInteger, .number: return value
        default: return nil
        }
    }
}

// MARK: - Lexer & parser

private enum ConditionToken: Equatable {
    case expression(String)
    case number(JSONValue)
    case string(String)
    case identifier(String)  // true, false, null
    case op(String)
    case leftParen, rightParen, leftBracket, rightBracket, dot
}

private struct ConditionParser {
    let source: String
    var tokens: [ConditionToken]
    var position = 0

    init(_ source: String) throws(Arazzo.Condition.ParseError) {
        self.source = source
        tokens = try Self.tokenize(source)
    }

    func fail(_ message: String) -> Arazzo.Condition.ParseError {
        .init(condition: source, message: message)
    }

    /// Tokenizes the string's Unicode scalars in place rather than its `Character`s: grapheme breaking is the slowest
    /// part of reading text, and `Character`'s `isWhitespace`, `isLetter` and `isNumber` are its first scalar's
    /// properties anyway. Token text is sliced from `source`, never rebuilt scalar by scalar.
    static func tokenize(_ source: String) throws(Arazzo.Condition.ParseError) -> [ConditionToken] {
        let scalars = source.unicodeScalars
        let end = scalars.endIndex
        var tokens: [ConditionToken] = []
        var i = scalars.startIndex
        func fail(_ message: String) -> Arazzo.Condition.ParseError {
            .init(condition: source, message: message)
        }
        /// The scalar after `index`, if any.
        func scalar(after index: String.Index) -> Unicode.Scalar? {
            let next = scalars.index(after: index)
            return next < end ? scalars[next] : nil
        }
        func endsExpression(_ c: Unicode.Scalar) -> Bool {
            switch c {
            case "(", ")", "<", ">", "=", "!", "&", "|", "[", "]", " ", "\t", "\n", "\r": true
            default: false
            }
        }
        while i < end {
            let c = scalars[i]
            if c.isConditionWhitespace {
                i = scalars.index(after: i)
                continue
            }
            switch c {
            case "$":
                var j = i
                while j < end, !endsExpression(scalars[j]) { j = scalars.index(after: j) }
                tokens.append(.expression(String(source[i..<j])))
                i = j
            case "'":
                var value = ""
                var j = scalars.index(after: i)
                var run = j
                var closed = false
                while j < end {
                    if scalars[j] == "'" {
                        value += source[run..<j]
                        j = scalars.index(after: j)
                        if j < end, scalars[j] == "'" {
                            value += "'"
                            j = scalars.index(after: j)
                            run = j
                            continue
                        }
                        closed = true
                        break
                    }
                    j = scalars.index(after: j)
                }
                guard closed else { throw fail("unterminated string literal") }
                tokens.append(.string(value))
                i = j
            case "(":
                tokens.append(.leftParen)
                i = scalars.index(after: i)
            case ")":
                tokens.append(.rightParen)
                i = scalars.index(after: i)
            case "[":
                tokens.append(.leftBracket)
                i = scalars.index(after: i)
            case "]":
                tokens.append(.rightBracket)
                i = scalars.index(after: i)
            case ".":
                // A leading '.' followed by digits is a number (e.g. .5).
                if scalar(after: i)?.isASCIIDigit == true,
                    tokens.last.map({ if case .rightBracket = $0 { false } else { true } }) ?? true
                {
                    fallthrough
                }
                tokens.append(.dot)
                i = scalars.index(after: i)
            case "-", "0"..."9":
                var j = i
                if scalars[j] == "-" { j = scalars.index(after: j) }
                var isInteger = true
                var previous: Unicode.Scalar = c
                while j < end {
                    let d = scalars[j]
                    guard
                        d.isASCIIDigit || d == "." || d == "e" || d == "E"
                            || ((d == "+" || d == "-") && (previous == "e" || previous == "E"))
                    else { break }
                    if !d.isASCIIDigit { isInteger = false }
                    previous = d
                    j = scalars.index(after: j)
                }
                let text = String(source[i..<j])
                guard let number = Double(text) else { throw fail("invalid number '\(text)'") }
                if isInteger, let integer = Int(text) {
                    tokens.append(.number(.integer(integer)))
                } else if isInteger, let integer = UInt64(text) {
                    tokens.append(.number(.unsignedInteger(integer)))
                } else {
                    tokens.append(.number(.number(number)))
                }
                i = j
            case "=", "!", "<", ">":
                if scalar(after: i) == "=" {
                    tokens.append(.op(String(c) + "="))
                    i = scalars.index(i, offsetBy: 2)
                } else if c == "=" {
                    throw fail("use '==' for equality")
                } else {
                    tokens.append(.op(String(c)))
                    i = scalars.index(after: i)
                }
            case "&", "|":
                guard scalar(after: i) == c else {
                    throw fail("use '\(c)\(c)' for logical operators")
                }
                tokens.append(.op(String(c) + String(c)))
                i = scalars.index(i, offsetBy: 2)
            default:
                if c.isConditionLetter || c == "_" {
                    var j = i
                    while j < end,
                        scalars[j].isConditionLetter || scalars[j].isConditionNumber || scalars[j] == "_"
                            || scalars[j] == "-"
                    {
                        j = scalars.index(after: j)
                    }
                    tokens.append(.identifier(String(source[i..<j])))
                    i = j
                } else {
                    throw fail("unexpected character '\(c)'")
                }
            }
        }
        return tokens
    }

    var current: ConditionToken? { position < tokens.count ? tokens[position] : nil }

    mutating func advance() -> ConditionToken? {
        defer { position += 1 }
        return current
    }

    mutating func parseCondition() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        guard !tokens.isEmpty else { throw fail("empty condition") }
        let condition = try parseOr()
        guard current == nil else { throw fail("unexpected token after end of condition") }
        return condition
    }

    mutating func parseOr() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        var lhs = try parseAnd()
        while current == .op("||") {
            position += 1
            lhs = .binary(lhs, .or, try parseAnd())
        }
        return lhs
    }

    mutating func parseAnd() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        var lhs = try parseComparison()
        while current == .op("&&") {
            position += 1
            lhs = .binary(lhs, .and, try parseComparison())
        }
        return lhs
    }

    mutating func parseComparison() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        let lhs = try parseUnary()
        if case .op(let symbol) = current, let op = Arazzo.Condition.BinaryOperator(rawValue: symbol),
            op != .and, op != .or
        {
            position += 1
            return .binary(lhs, op, try parseUnary())
        }
        return lhs
    }

    mutating func parseUnary() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        if current == .op("!") {
            position += 1
            return .not(try parseUnary())
        }
        return try parsePrimary()
    }

    mutating func parsePrimary() throws(Arazzo.Condition.ParseError) -> Arazzo.Condition {
        guard let token = advance() else { throw fail("unexpected end of condition") }
        switch token {
        case .leftParen:
            let inner = try parseOr()
            guard advance() == .rightParen else { throw fail("missing ')'") }
            return inner
        case .number(let value):
            return .literal(value)
        case .string(let value):
            return .literal(.string(value))
        case .identifier(let name):
            switch name {
            case "true": return .literal(.bool(true))
            case "false": return .literal(.bool(false))
            case "null": return .literal(.null)
            default: throw fail("unknown identifier '\(name)'")
            }
        case .expression(let text):
            let expression: Arazzo.RuntimeExpression
            do {
                expression = try Arazzo.RuntimeExpression(text)
            } catch {
                throw fail("\(error)")
            }
            var accessors: [Arazzo.Condition.Accessor] = []
            while true {
                if current == .leftBracket {
                    position += 1
                    switch advance() {
                    case .number(.integer(let index))?:
                        accessors.append(.index(index))
                    case .string(let key)?:
                        accessors.append(.property(key))
                    default:
                        throw fail("expected an index or quoted key inside '[]'")
                    }
                    guard advance() == .rightBracket else { throw fail("missing ']'") }
                } else if current == .dot, accessors.isEmpty == false {
                    position += 1
                    guard case .identifier(let name)? = advance() else {
                        throw fail("expected a property name after '.'")
                    }
                    accessors.append(.property(name))
                } else {
                    break
                }
            }
            return .expression(expression, accessors: accessors)
        default:
            throw fail("unexpected token")
        }
    }
}

extension Unicode.Scalar {
    // `Character.isWhitespace`, `isLetter` and `isNumber` on a scalar, without a property lookup for ASCII.

    fileprivate var isConditionWhitespace: Bool {
        isASCII ? value == 0x20 || (0x09...0x0D).contains(value) : properties.isWhitespace
    }

    fileprivate var isConditionLetter: Bool {
        isASCII ? ("a"..."z").contains(self) || ("A"..."Z").contains(self) : properties.isAlphabetic
    }

    fileprivate var isConditionNumber: Bool {
        isASCII ? isASCIIDigit : properties.numericType != nil
    }

    fileprivate var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
