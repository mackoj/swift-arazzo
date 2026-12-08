import ArazzoKit
import ArazzoKitBuilder
import ArazzoKitYAML
import Foundation
import Testing

/// One workflow, three entry points: `adopt-pet.arazzo.json` decoded with ArazzoKit, `adopt-pet.arazzo.yaml` loaded
/// with ArazzoKitYAML, and the same workflow built with ArazzoKitBuilder's typed references give one model.
@Suite("JSON, YAML and builder parity")
struct ParityTests {
    /// The workflow written with typed references: the second step's input is the first step's output.
    static let built = Arazzo.Document {
        Info(title: "Adopt a pet", version: "1.0.0")
        Source("petstore", url: "https://example.com/petstore.openapi.yaml", type: .openapi)

        Workflow("adoptPet") {
            let status = Input("status", schema: ["type": "string"])
            status
            let findPet = Step("findPet", operationId: "findPetsByStatus") {
                Parameter("status", in: .query, value: status.expression)
                SuccessCriterion("$statusCode == 200")
                Output("petId", "$response.body#/0/id")
            }
            findPet
            let adopt = Step("adopt", operationId: "adoptPet") {
                Parameter("petId", in: .path, value: findPet.output("petId"))
                SuccessCriterion("$statusCode == 201")
                Output("adoptionId", "$response.body#/id")
            }
            adopt
            Output("adoptionId", adopt.output("adoptionId"))
        }
    }

    @Test func theThreeEntryPointsGiveOneModel() throws {
        let json = try Arazzo.Document(
            json: Data(contentsOf: Fixtures.directory.appendingPathComponent("adopt-pet.arazzo.json")))
        let yaml = try Fixtures.document("adopt-pet.arazzo.yaml", strict: true)

        #expect(json == yaml)
        #expect(json == Self.built)
        // `==` ignores key order; the encoded form does not.
        #expect(try json.jsonData() == Self.built.jsonData())
        #expect(json.validate() == [])
        #expect(yaml.validate() == Self.built.validate())
    }

    @Test func aBrokenReferenceIsReportedTheSameWayFromEachEntryPoint() throws {
        let broken = "$steps.findPets.outputs.petId"
        let json = try Arazzo.Document(
            json: Data(
                try Fixtures.text("adopt-pet.arazzo.json")
                    .replacing("$steps.findPet.outputs.petId", with: broken).utf8))
        let yaml = try Arazzo.Document(
            yaml: try Fixtures.text("adopt-pet.arazzo.yaml").replacing("$steps.findPet.outputs.petId", with: broken))
        var built = Self.built
        built.workflows[0].steps[1].parameters[0] = .inline(
            Arazzo.Parameter(name: "petId", in: .path, value: .expression(expression(broken))))

        let expected = [
            Arazzo.ValidationIssue(
                severity: .error, path: "/workflows/0/steps/1/parameters/0/value", workflowId: "adoptPet",
                stepId: "adopt",
                message: "'\(broken)' references unknown step 'findPets' in workflow 'adoptPet'.",
                rule: "runtime-expressions")
        ]
        #expect(json.validate() == expected)
        #expect(yaml.validate() == expected)
        #expect(built.validate() == expected)
    }
}
