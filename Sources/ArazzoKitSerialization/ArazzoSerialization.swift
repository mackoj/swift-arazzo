#if Serialization
#if canImport(SerializationJSON)
public import ArazzoKit
public import Serialization
public import SerializationJSON

/// Adapters for using Arazzo values with Swift Serialization's JSON format.
public enum ArazzoSerialization {
    /// Reads a JSON description with Swift Serialization and applies ArazzoKit's decoding options.
    ///
    /// - Throws: `DeserializationError` for malformed JSON or a description rejected by the options.
    public static func decode(
        _ bytes: [UInt8], options: Arazzo.DecodingOptions = .init()
    ) throws -> Arazzo.Document {
        let value = try JSONDeserializer().deserialize(JSONPrimitive.self, from: bytes.span.bytes)
        return try document(value, options: options, base: .init([]))
    }

    /// Writes a description as compact JSON using Swift Serialization.
    ///
    /// - Throws: `SerializationError` if the description cannot be represented as JSON.
    public static func encode(_ document: Arazzo.Document) throws -> [UInt8] {
        try JSONSerializer().serialize(Document(document)) { span in
            // The array copies the bytes before the span's lifetime ends.
            span.withUnsafeBytes { unsafe Array($0) }
        }
    }

    /// A JSON-serializable wrapper around an Arazzo Description.
    ///
    /// This bridges through ArazzoKit's order-preserving JSON value and Codable implementation, so it preserves
    /// extensions and the semantics of the existing models. It is not a native, direct-to-model decoder.
    public struct Document: Hashable, Sendable, JSONSerializable, JSONDeserializable {
        /// The wrapped description.
        public var document: Arazzo.Document

        /// Wraps an existing description for serialization.
        public init(_ document: Arazzo.Document) {
            self.document = document
        }

        /// Deserializes using ArazzoKit's default, lenient decoding options.
        public static func deserialize<D: JSONDeserializerProtocol & ~Copyable & ~Escapable>(
            from deserializer: consuming D
        ) throws(DeserializationError) -> Self {
            let path = deserializer.structurePath
            let primitive = try deserializer.deserializeJSONPrimitive()
            return try Self(ArazzoSerialization.document(primitive, options: .init(), base: path))
        }

        /// Serializes the description as JSON, preserving field and map order and rejecting non-finite numbers.
        public func serialize<S: JSONSerializerProtocol & ~Copyable & ~Escapable>(
            to serializer: consuming S
        ) throws(SerializationError) {
            let base = serializer.structurePath
            let value: JSONValue
            do {
                value = try JSONValueEncoder().encode(document)
            } catch {
                throw .invalidValue(
                    "Arazzo description", at: base, message: "Could not encode the description as JSON.")
            }
            let converted: JSONPrimitive
            do {
                converted = try primitive(value)
            } catch {
                throw SerializationError(
                    error.kind, at: .init(base.components + (error.structurePath?.components ?? [])),
                    message: error.message)
            }
            try converted.serialize(to: serializer)
        }
    }

    private static func document(
        _ primitive: JSONPrimitive, options: Arazzo.DecodingOptions, base: StructurePath
    ) throws(DeserializationError) -> Arazzo.Document {
        do {
            let value = try jsonValue(primitive)
            return try JSONValueDecoder(userInfo: [Arazzo.DecodingOptions.key: options]).decode(
                Arazzo.Document.self, from: value)
        } catch let error as DecodingError {
            func path(_ context: DecodingError.Context) -> StructurePath {
                StructurePath(
                    base.components
                        + context.codingPath.map { key in
                            key.intValue.map { .index($0) } ?? .stringKey(key.stringValue)
                        })
            }
            switch error {
            case .dataCorrupted(let context):
                throw .dataCorrupted(at: path(context), message: context.debugDescription)
            case .keyNotFound(let key, let context):
                throw .keyNotFound(key.stringValue, at: path(context), message: context.debugDescription)
            case .typeMismatch(let type, let context):
                throw .typeMismatch(
                    expected: String(describing: type), found: "JSON value", at: path(context),
                    message: context.debugDescription)
            case .valueNotFound(let type, let context):
                throw .valueNotFound(
                    expected: String(describing: type), at: path(context), message: context.debugDescription)
            @unknown default:
                throw .dataCorrupted(at: base, message: "Invalid Arazzo description.")
            }
        } catch {
            throw .dataCorrupted(at: base, message: "Invalid JSON value in Arazzo description.")
        }
    }

    private static func jsonValue(_ value: JSONPrimitive) throws -> JSONValue {
        switch value {
        case .null: return .null
        case .bool(let value): return .bool(value)
        case .string(let value): return .string(value)
        case .number(let value): return try JSONValue(parsing: value.extendedPrecisionRepresentation)
        case .array(let values): return .array(try values.map(jsonValue))
        case .dictionary(let values):
            var object = OrderedDictionary<String, JSONValue>()
            for (key, value) in values { object[key] = try jsonValue(value) }
            return .object(object)
        }
    }

    private static func primitive(_ value: JSONValue) throws(SerializationError) -> JSONPrimitive {
        switch value {
        case .null: return .null
        case .bool(let value): return .bool(value)
        case .string(let value): return .string(value)
        case .integer(let value): return .number(.init(extendedPrecisionRepresentation: String(value)))
        case .number(let number):
            guard number.isFinite else { throw .invalidValue("non-finite number") }
            return .number(.init(extendedPrecisionRepresentation: value.jsonString))
        case .array(let values):
            var result: [JSONPrimitive] = []
            result.reserveCapacity(values.count)
            for (index, value) in values.enumerated() {
                do {
                    result.append(try primitive(value))
                } catch {
                    throw prefix(error, component: .index(index))
                }
            }
            return .array(result)
        case .object(let values):
            var result: [(key: String, value: JSONPrimitive)] = []
            result.reserveCapacity(values.count)
            for (key, value) in values {
                do {
                    result.append((key: key, value: try primitive(value)))
                } catch {
                    throw prefix(error, component: .stringKey(key))
                }
            }
            return .dictionary(result)
        }
    }

    private static func prefix(_ error: SerializationError, component: StructurePath.Component) -> SerializationError {
        SerializationError(
            error.kind, at: .init([component] + (error.structurePath?.components ?? [])), message: error.message)
    }
}
#else
#error("The Serialization trait requires SWIFT_SERIALIZATION=1 when resolving and building the package.")
#endif
#endif
