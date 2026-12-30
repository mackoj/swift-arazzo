public import ArazzoKit
import JSONPathSerialization
import SerializationJSON
import YAML
import YAMLSerialization

/// Benchmark-only pipelines using the upstream serialization bridges with Arazzo's existing Codable models.
public enum UpstreamCodecs {
    /// Decode workflow IDs selected by JSONPath using the upstream common decoder.
    public static func decodeWorkflowIDs(_ values: [JSONValue]) throws -> [String] {
        try CommonJSONValueDecoder().decode(String.self, from: values)
    }

    /// Encode selected workflow IDs using the upstream common encoder.
    public static func encodeWorkflowIDs(_ values: [String]) throws -> JSONValue {
        try CommonJSONValueEncoder().encode(values)
    }

    /// Decode JSON through the upstream JSONValue conformance and Arazzo's existing Codable models.
    public static func decodeJSON(
        _ bytes: [UInt8], options: Arazzo.DecodingOptions = .init()
    ) throws -> Arazzo.Document {
        let value = try JSONDeserializer().deserialize(JSONValue.self, from: bytes.span.bytes)
        return try document(value, options: options)
    }

    /// Encode an Arazzo description through the upstream JSONValue conformance.
    public static func encodeJSON(_ document: Arazzo.Document) throws -> [UInt8] {
        let value = try JSONValueEncoder().encode(document)
        return try JSONSerializer().serialize(value) { span in
            // The array copies the bytes before the span's lifetime ends.
            span.withUnsafeBytes { unsafe Array($0) }
        }
    }

    /// Decode YAML through the upstream YAML and JSONValue conformances.
    public static func decodeYAML(
        _ text: String, options: Arazzo.DecodingOptions = .init()
    ) throws -> Arazzo.Document {
        let decoder = CommonYAMLDecoder(options: YAML.Options(lenientFlowIndentation: true))
        return try document(decoder.decode(JSONValue.self, from: text), options: options)
    }

    /// Encode an Arazzo description through the upstream JSONValue and YAML conformances.
    public static func encodeYAML(_ document: Arazzo.Document) throws -> String {
        var options = YAML.Emitter.Options()
        options.allowUnicode = true
        let value = try JSONValueEncoder().encode(document)
        return try CommonYAMLEncoder(options: options).encode(value)
    }

    private static func document(_ value: JSONValue, options: Arazzo.DecodingOptions) throws -> Arazzo.Document {
        try JSONValueDecoder(userInfo: [Arazzo.DecodingOptions.key: options]).decode(Arazzo.Document.self, from: value)
    }
}
