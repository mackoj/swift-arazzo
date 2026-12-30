import ArazzoKit
import ArazzoKitYAML
import Foundation
import Testing
import UpstreamCodecs

@Suite("Upstream Serialization integration")
struct UpstreamIntegrationTests {
    let json =
        #"{"arazzo":"1.0.1","info":{"title":"T","version":"1"},"sourceDescriptions":[],"workflows":[],"x-extra":{"z":1,"a":null}}"#

    @Test func jsonRoundTripPreservesValuesAndOrder() throws {
        let expected = try Arazzo.Document(json: Data(json.utf8))
        let decoded = try UpstreamCodecs.decodeJSON(Array(json.utf8))
        #expect(decoded == expected)
        #expect(decoded.vendorExtensions["x-extra"]?.objectValue?.keys == ["z", "a"])
        let roundTrip = try UpstreamCodecs.decodeJSON(UpstreamCodecs.encodeJSON(decoded))
        #expect(roundTrip == expected)
        #expect(roundTrip.vendorExtensions["x-extra"]?.objectValue?.keys == ["z", "a"])
    }

    @Test func yamlRoundTripPreservesValuesAndOrder() throws {
        let yaml = """
            arazzo: "1.0.1"
            info: {title: T, version: "1"}
            sourceDescriptions: []
            workflows: []
            x-extra: {z: 1, a: null}
            """
        let expected = try Arazzo.Document(yaml: yaml)
        let decoded = try UpstreamCodecs.decodeYAML(yaml)
        #expect(decoded == expected)
        #expect(decoded.vendorExtensions["x-extra"]?.objectValue?.keys == ["z", "a"])
        let roundTrip = try UpstreamCodecs.decodeYAML(UpstreamCodecs.encodeYAML(decoded))
        #expect(roundTrip == expected)
        #expect(roundTrip.vendorExtensions["x-extra"]?.objectValue?.keys == ["z", "a"])
    }

    @Test func malformedAndStrictInputsFail() {
        #expect(throws: (any Error).self) { try UpstreamCodecs.decodeJSON(Array("{".utf8)) }
        #expect(throws: (any Error).self) { try UpstreamCodecs.decodeYAML("arazzo: [") }
        let unknown = json.dropLast() + #","unknown":1}"#
        #expect(throws: (any Error).self) {
            try UpstreamCodecs.decodeJSON(Array(unknown.utf8), options: .init(strict: true))
        }
        #expect(throws: (any Error).self) {
            try UpstreamCodecs.decodeYAML(String(unknown), options: .init(strict: true))
        }
    }

    @Test(arguments: [
        "ExtendedParametersExample.arazzo.yaml", "FAPI-PAR.arazzo.yaml", "LoginAndRetrievePets.arazzo.yaml",
        "bnpl-arazzo.yaml", "oauth.arazzo.yaml", "pet-coupons.arazzo.yaml",
        "pet-purchase-spec-example-1.1.arazzo.yaml", "async-order-1.1.arazzo.yaml",
        "support-matrix-1.0.arazzo.yaml", "adopt-pet.arazzo.yaml",
    ])
    func publishedDescriptions(_ name: String) throws {
        let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Tests/ArazzoKitTests/Fixtures")
        let text = try String(contentsOf: directory.appendingPathComponent(name), encoding: .utf8)
        let expected = try Arazzo.Document(yaml: text)
        let decoded = try UpstreamCodecs.decodeYAML(text)
        #expect(decoded == expected)
        #expect(try UpstreamCodecs.decodeJSON(UpstreamCodecs.encodeJSON(decoded)) == expected)
        #expect(try UpstreamCodecs.decodeYAML(UpstreamCodecs.encodeYAML(decoded)) == expected)
    }

    @Test func workflowIDsUseCommonJSONValueCoders() throws {
        let value = try JSONValue(parsing: #"{"workflows":[{"workflowId":"first"},{"workflowId":"second"}]}"#)
        let selected = try JSONPath("$.workflows[*].workflowId").values(in: value)
        let ids = try UpstreamCodecs.decodeWorkflowIDs(selected)
        #expect(ids == ["first", "second"])
        #expect(try UpstreamCodecs.encodeWorkflowIDs(ids) == .array(selected))
    }

    @Test func duplicateJSONMembersMatchExistingDecoder() throws {
        let json =
            #"{"arazzo":"1.0.1","info":{"title":"T","version":"1"},"sourceDescriptions":[],"workflows":[],"x-extra":{"z":1,"a":null,"z":2}}"#
        let expected = try Arazzo.Document(json: Data(json.utf8))
        let actual = try UpstreamCodecs.decodeJSON(Array(json.utf8))
        #expect(actual == expected)
        #expect(actual.vendorExtensions["x-extra"]?.objectValue?.keys == ["z", "a"])
    }
}
