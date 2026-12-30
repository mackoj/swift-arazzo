import ArazzoKit
import ArazzoKitBuilder
import ArazzoKitYAML
#if ARAZZO_SERIALIZATION
import ArazzoKitSerialization
#endif
import Testing

/// Everyday use of the three products from another package, through their public API only.
struct ConsumerTests {
    #if ARAZZO_SERIALIZATION
    @Test func swiftSerializationRoundTrip() throws {
        let document = try Arazzo.Document(yaml: Self.yaml)
        #expect(try ArazzoSerialization.decode(ArazzoSerialization.encode(document)) == document)
    }
    #endif

    static let yaml = """
        arazzo: 1.0.1
        info:
          title: Pets
          version: 1.0.0
        sourceDescriptions:
          - name: petstore
            url: https://example.com/openapi.yaml
            type: openapi
        workflows:
          - workflowId: adopt
            steps:
              - stepId: getPet
                operationId: getPetById
                successCriteria:
                  - condition: $statusCode == 200
                outputs:
                  name: $response.body#/name
            outputs:
              adoptedName: $steps.getPet.outputs.name
        """

    @Test func decodesYAMLAndBuildsTheSameWorkflow() throws {
        let decoded = try Arazzo.Document(yaml: Self.yaml)
        let built = Arazzo.Document {
            Info(title: "Pets", version: "1.0.0")
            Source("petstore", url: "https://example.com/openapi.yaml", type: .openapi)
            Workflow("adopt") {
                Step("getPet", operationId: "getPetById") {
                    SuccessCriterion("$statusCode == 200")
                    Output("name", "$response.body#/name")
                }
                Output("adoptedName", "$steps.getPet.outputs.name")
            }
        }
        #expect(decoded.validate().isEmpty)
        #expect(decoded.workflows == built.workflows)
    }

    @Test func roundTripsThroughJSON() throws {
        let document = try Arazzo.Document(yaml: Self.yaml)
        let json = try document.jsonData()
        #expect(try Arazzo.Document(json: json) == document)
    }

    @Test func sharesADocumentAndAContextAcrossTasks() async throws {
        let document = try Arazzo.Document(yaml: Self.yaml)
        var context = Arazzo.EvaluationContext()
        context.statusCode = 200
        let criteria = try #require(document.workflow(id: "adopt")?.steps.first?.successCriteria)
        let results = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<16 {
                group.addTask { [context] in document.validate().isEmpty && criteria.areSatisfied(in: context) }
            }
            return await group.reduce(into: []) { $0.append($1) }
        }
        #expect(results == Array(repeating: true, count: 16))
    }
}
