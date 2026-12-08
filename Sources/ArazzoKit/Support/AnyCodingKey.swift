import JSONPath
/// A coding key that can represent any string or integer key.
struct AnyCodingKey: CodingKey, Hashable, Sendable, ExpressibleByStringLiteral {
    var stringValue: String
    var intValue: Int?

    init(_ string: String) {
        stringValue = string
        intValue = nil
    }

    init(stringValue: String) { self.init(stringValue) }

    init(intValue: Int) {
        stringValue = String(intValue)
        self.intValue = intValue
    }

    init(stringLiteral value: String) { self.init(value) }
}
