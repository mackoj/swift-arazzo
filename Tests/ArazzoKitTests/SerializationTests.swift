#if Serialization
import ArazzoKit
import ArazzoKitSerialization
import Foundation
import Serialization
import SerializationJSON
import Testing

@Suite("Swift Serialization")
struct SerializationTests {
    @Test func documentRoundTrip() throws {
        let json =
            #"{"arazzo":"1.0.1","info":{"title":"T","version":"1"},"sourceDescriptions":[],"workflows":[],"x-data":{"z":1,"a":null}}"#
        let document = try JSONDeserializer().deserialize(
            ArazzoSerialization.Document.self, from: Array(json.utf8).span.bytes)
        let bytes: [UInt8] = try JSONSerializer().serialize(document) { span in
            // The array copies the bytes before the span's lifetime ends.
            span.withUnsafeBytes { unsafe Array($0) }
        }
        let decoded = try JSONDeserializer().deserialize(ArazzoSerialization.Document.self, from: bytes.span.bytes)
        #expect(decoded.document == document.document)
        #expect(decoded.document.vendorExtensions["x-data"]?.objectValue?.keys == ["z", "a"])
    }

    @Test func rejectsInvalidDocument() {
        let bytes = Array(#"{"info":{}}"#.utf8)
        #expect(throws: DeserializationError.self) {
            try JSONDeserializer().deserialize(ArazzoSerialization.Document.self, from: bytes.span.bytes)
        }
    }

    @Test func strictOptionsAndMalformedJSON() throws {
        let bytes = Array(
            #"{"arazzo":"1.0.1","info":{"title":"T","version":"1"},"sourceDescriptions":[],"workflows":[],"unexpected":1}"#
                .utf8)
        _ = try ArazzoSerialization.decode(bytes)
        #expect(throws: DeserializationError.self) {
            try ArazzoSerialization.decode(bytes, options: .init(strict: true))
        }
        #expect(throws: DeserializationError.self) {
            try ArazzoSerialization.decode(Array(#"{"arazzo": "#.utf8))
        }
        #expect(throws: DeserializationError.self) {
            try ArazzoSerialization.decode([0xFF])
        }
    }

    @Test func rejectsNonFiniteNumbers() throws {
        var document = try Fixtures.document("adopt-pet.arazzo.yaml")
        document.vendorExtensions["x-invalid"] = .number(.infinity)
        do {
            _ = try ArazzoSerialization.encode(document)
            Issue.record("Expected a non-finite number to fail")
        } catch let error as SerializationError {
            #expect(error.structurePath?.description == "x-invalid")
        }
    }

    @Test func numbersAndDuplicateKeysMatchExistingDecoder() throws {
        let json =
            #"{"arazzo":"1.0.1","info":{"title":"T","version":"1"},"sourceDescriptions":[],"workflows":[],"x-data":{"large":9223372036854775807,"fraction":1.25,"a":1,"a":2}}"#
        let expected = try Arazzo.Document(json: Data(json.utf8))
        let actual = try ArazzoSerialization.decode(Array(json.utf8))
        #expect(actual == expected)
        #expect(actual.vendorExtensions["x-data"]?.objectValue?.keys == ["large", "fraction", "a"])
        #expect(try ArazzoSerialization.decode(ArazzoSerialization.encode(actual)) == expected)
    }

    @Test(arguments: Fixtures.all)
    func publishedDescriptionsRoundTrip(_ name: String) throws {
        let expected = try Fixtures.document(name)
        let bytes = try ArazzoSerialization.encode(expected)
        #expect(try ArazzoSerialization.decode(bytes) == expected)
    }

    @Test func nestedErrorsRetainTheirPath() {
        let bytes = Array(#"[{"arazzo":"1.0.1","info":{},"sourceDescriptions":[],"workflows":[]}]"#.utf8)
        do {
            _ = try JSONDeserializer().deserialize([ArazzoSerialization.Document].self, from: bytes.span.bytes)
            Issue.record("Expected an invalid description to fail")
        } catch {
            #expect(error.structurePath?.description == "[0].info")
            guard case .keyNotFound(.stringKey(let key)) = error.kind else {
                Issue.record("Expected a missing key error")
                return
            }
            #expect(key == "title")
        }
    }
}
#endif
