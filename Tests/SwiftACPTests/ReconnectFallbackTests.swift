import Foundation
import JSONFoundation
import SwiftACP
import Testing

/// These checks use the public library API without linking ACPXCore.
struct ReconnectFallbackTests {
    private struct Wrapped: ErrorWithCause {
        let cause: Error?
    }

    private struct Described: LocalizedError {
        var errorDescription: String? { "Session abc-123 not found" }
    }

    @Test func cursorInvalidParamsIdentifiesAMissingSession() {
        let error = JSONRPCErrorBody(
            code: -32602, message: "Invalid params",
            data: .object(["message": .string("Session \"abc-123\" not found")]))
        #expect(ReconnectFallback.isResourceNotFound(error))
        #expect(ReconnectFallback.agentError(in: error) == error)
        #expect(ReconnectFallback.outcome(
            after: error, sameSessionOnly: false, sessionHasAgentMessages: true) == .startFresh)
        #expect(!ReconnectFallback.isResourceNotFound(
            JSONRPCErrorBody(code: -32602, message: "Invalid params")))
    }

    @Test func recognisesCodesTextDataAndCauses() {
        for code in [-32001, -32002] {
            #expect(ReconnectFallback.isResourceNotFound(JSONRPCErrorBody(code: code, message: "gone")))
        }
        for text in ["RESOURCE_NOT_FOUND", "Resource not found", "Session not found", "Unknown session",
                     "Invalid session identifier", "Session 'abc-123' not found"] {
            #expect(ReconnectFallback.isResourceNotFound(JSONRPCErrorBody(code: -32000, message: text)))
        }
        let error = JSONRPCErrorBody(
            code: -32603, message: "Internal error",
            data: .object(["details": .array([.object(["cause": .string("unknown session")])])]))
        let wrapped = Wrapped(cause: Wrapped(cause: error))
        #expect(ReconnectFallback.isResourceNotFound(wrapped))
        #expect(ReconnectFallback.agentError(in: wrapped) == error)
        #expect(ReconnectFallback.isResourceNotFound(Described()))
        #expect(ReconnectFallback.agentError(in: Described()) == nil)
        #expect(!ReconnectFallback.isResourceNotFound(Wrapped(cause: nil)))
    }

    @Test func causeSearchIsBounded() {
        let error = JSONRPCErrorBody(code: -32002, message: "gone")
        var wrapped: Error = error
        for _ in 0 ..< 4 { wrapped = Wrapped(cause: wrapped) }
        #expect(ReconnectFallback.agentError(in: wrapped) == error)
        wrapped = Wrapped(cause: wrapped)
        #expect(ReconnectFallback.agentError(in: wrapped) == nil)
    }

    @Test func fallbackKeepsTheExistingDecisionOrder() {
        let notFound = JSONRPCErrorBody(code: -32002, message: "Resource not found")
        let internalError = JSONRPCErrorBody(code: -32603, message: "Internal error")
        func outcome(_ error: Error, same: Bool = false, messages: Bool = true) -> ReconnectFallback.Outcome {
            ReconnectFallback.outcome(after: error, sameSessionOnly: same, sessionHasAgentMessages: messages)
        }
        #expect(outcome(CancellationError(), same: true) == .surface)
        #expect(outcome(notFound, same: true) == .refuse)
        #expect(outcome(SessionReconnectUnsupported(), same: true) == .refuse)
        #expect(outcome(SessionReconnectUnsupported()) == .startFresh)
        #expect(outcome(notFound) == .startFresh)
        #expect(outcome(internalError) == .surface)
        #expect(outcome(internalError, messages: false) == .startFresh)
        let timeout = TimeoutError(milliseconds: 100)
        #expect(outcome(timeout, messages: false) == .surface)
        #expect(!ReconnectFallback.shouldStartFresh(after: timeout, sessionHasAgentMessages: false))
        #expect(timeout.errorDescription == "Timed out after 100ms")
        for code in [-32601, -32602] {
            #expect(ReconnectFallback.shouldStartFresh(
                after: JSONRPCErrorBody(code: code, message: "unsupported"), sessionHasAgentMessages: true))
        }
        #expect(!ReconnectFallback.shouldStartFresh(
            after: JSONRPCErrorBody(code: -32000, message: "Authentication required"), sessionHasAgentMessages: false))
    }
}
