// YAML support is compiled only with the `YAML` package trait (on by default).
#if YAML
public import ArazzoKit
import YAML

#if canImport(FoundationEssentials)
public import FoundationEssentials
#else
public import Foundation
#endif

extension Arazzo.Document {
    /// Decodes an Arazzo Description from YAML (or JSON, which is valid YAML 1.2).
    ///
    /// Map ordering in the source document is preserved.
    ///
    /// - Throws: `YAML.Error` when the text is not YAML, and `DecodingError` when it is not an Arazzo Description
    ///   (or, with `options.strict`, holds unknown properties or invalid expressions). Untyped because both come from
    ///   swift-yaml and Swift's `Decoder`, not from this library.
    public init(yaml: String, options: Arazzo.DecodingOptions = .init()) throws {
        self = try ArazzoYAML.decode(Self.self, from: yaml, options: options)
    }

    /// Decodes an Arazzo Description from UTF-8 YAML (or JSON) data.
    ///
    /// - Throws: `DecodingError.dataCorrupted` when the data is not UTF-8, and otherwise what ``init(yaml:options:)``
    ///   throws.
    public init(yaml data: Data, options: Arazzo.DecodingOptions = .init()) throws {
        guard let string = String(data: data, encoding: .utf8) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "The data is not valid UTF-8."))
        }
        try self.init(yaml: string, options: options)
    }

    /// Decodes an Arazzo Description from JSON or YAML data, read as JSON when its first non-whitespace byte is `{`.
    ///
    /// - Throws: What `init(json:options:)` or ``init(yaml:options:)`` throws, for the format it was read as.
    public init(jsonOrYAML data: Data, options: Arazzo.DecodingOptions = .init()) throws {
        let firstNonWhitespace = data.first { !(" \t\r\n" as String).utf8.contains($0) }
        if firstNonWhitespace == UInt8(ascii: "{") {
            try self.init(json: data, options: options)
        } else {
            try self.init(yaml: data, options: options)
        }
    }

    /// Encodes the description as YAML, preserving field order.
    ///
    /// - Throws: `EncodingError` or `YAML.Error`, from swift-yaml's encoder; a description built from the model types
    ///   encodes.
    public func yamlString(sortKeys: Bool = false) throws -> String {
        try ArazzoYAML.encode(self, sortKeys: sortKeys)
    }
}

/// A YAML coder for any Arazzo type (documents, workflows, steps, ...).
public enum ArazzoYAML {
    /// How documents are read: YAML 1.2, except that a flow collection's lines may sit at their parent's indentation
    /// (a closing `]` under its key), as libyaml read them before 0.2.0.
    static let yamlOptions = YAML.Options(lenientFlowIndentation: true)

    /// Decodes any Arazzo type from YAML (or JSON) text, keeping map order.
    ///
    /// - Throws: `YAML.Error` when the text is not YAML, and `DecodingError` when it does not decode as `T`. Untyped
    ///   because both come from swift-yaml and Swift's `Decoder`, not from this library.
    public static func decode<T: Decodable>(
        _ type: T.Type, from yaml: String, options: Arazzo.DecodingOptions = .init()
    ) throws -> T {
        try YAML.Decoder(options: yamlOptions, userInfo: [Arazzo.DecodingOptions.key: options]).decode(type, from: yaml)
    }

    /// Encodes any Arazzo type as YAML, keeping field order (unless `sortKeys`).
    ///
    /// - Throws: `EncodingError` or `YAML.Error`, from swift-yaml's encoder.
    public static func encode<T: Encodable>(_ value: T, sortKeys: Bool = false) throws -> String {
        var options = YAML.Emitter.Options()
        options.sortKeys = sortKeys
        options.allowUnicode = true
        return try YAML.Encoder(options: options).encode(value)
    }
}
#endif
