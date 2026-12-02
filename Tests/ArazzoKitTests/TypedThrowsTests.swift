import ArazzoKit
import Testing

/// The parsing and resolution entry points declare the one error they throw (SE-0413), so a closure typed
/// `throws(E)` can call them and a `catch` binds `E` without a cast. Each test fails to compile if its entry point
/// goes back to an untyped `throws`.
@Suite("Typed throws")
struct TypedThrowsTests {
    @Test func runtimeExpressionThrowsParseError() {
        let result: Result<Arazzo.RuntimeExpression, Arazzo.RuntimeExpression.ParseError> = Result {
            () throws(Arazzo.RuntimeExpression.ParseError) in
            try Arazzo.RuntimeExpression("$nope")
        }
        guard case .failure(let error) = result else {
            Issue.record("'$nope' parsed")
            return
        }
        #expect(error.expression == "$nope")
        #expect(error.message == "unknown expression prefix")
    }

    @Test func conditionThrowsParseError() {
        let result: Result<Arazzo.Condition, Arazzo.Condition.ParseError> = Result {
            () throws(Arazzo.Condition.ParseError) in
            try Arazzo.Condition("$statusCode = 200")
        }
        guard case .failure(let error) = result else {
            Issue.record("'$statusCode = 200' parsed")
            return
        }
        #expect(error.condition == "$statusCode = 200")
        #expect(error.message == "use '==' for equality")
    }

    @Test func resolutionThrowsResolutionError() {
        let workflow = Arazzo.Workflow(
            workflowId: "wf",
            inputs: Arazzo.JSONSchema(["$ref": "#/components/inputs/missing"]),
            steps: [
                .init(
                    stepId: "s", target: .operationId("op"),
                    parameters: [.reusable(.init(.parameters, "missing"))],
                    onSuccess: [.reusable(.init(.successActions, "missing"))],
                    onFailure: [.reusable(.init(.failureActions, "missing"))])
            ])
        let document = makeDocument(workflows: [workflow])
        let step = workflow.steps[0]
        let parameters: Result<[Arazzo.Parameter], Arazzo.ResolutionError> = Result {
            () throws(Arazzo.ResolutionError) in
            try document.effectiveParameters(for: step, in: workflow)
        }
        let success: Result<[Arazzo.SuccessAction], Arazzo.ResolutionError> = Result {
            () throws(Arazzo.ResolutionError) in
            try document.effectiveSuccessActions(for: step, in: workflow)
        }
        let failure: Result<[Arazzo.FailureAction], Arazzo.ResolutionError> = Result {
            () throws(Arazzo.ResolutionError) in
            try document.effectiveFailureActions(for: step, in: workflow)
        }
        let inputs: Result<Arazzo.JSONSchema?, Arazzo.ResolutionError> = Result { () throws(Arazzo.ResolutionError) in
            try document.resolvedInputs(for: workflow)
        }
        #expect(parameters.failure?.reference == "$components.parameters.missing")
        #expect(success.failure?.reference == "$components.successActions.missing")
        #expect(failure.failure?.reference == "$components.failureActions.missing")
        #expect(inputs.failure?.reference == "#/components/inputs/missing")
    }

    @Test func executionOrderThrowsDependencyCycleError() {
        let workflow = Arazzo.Workflow(
            workflowId: "wf",
            steps: [
                .init(stepId: "a", target: .operationId("a"), dependsOn: ["b"]),
                .init(stepId: "b", target: .operationId("b"), dependsOn: ["a"]),
            ])
        do {
            _ = try workflow.executionOrder()
            Issue.record("the cycle was not detected")
        } catch {
            #expect(Set(error.stepIds) == ["a", "b"])
        }
    }
}

extension Result {
    fileprivate var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
