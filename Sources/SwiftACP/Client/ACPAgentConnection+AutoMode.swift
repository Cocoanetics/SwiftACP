import Foundation
import JSONFoundation

// Claude's adapter opens sessions in Claude Code's `auto` mode; the connection takes them
// out of it (issue #365).
//
// Split from `ACPAgentConnection.swift` to keep that file inside the 500-line limit.
extension ACPAgentConnection {
    /// Switch each session opened from now on out of the agent's `auto` mode — set for
    /// Claude's adapter.
    ///
    /// From claude-agent-acp 0.101.0 a session starts in Claude Code's `auto` mode, where
    /// Claude's own classifier approves its tool calls and no `session/request_permission`
    /// reaches the client: `deny-all` and `approve-reads` would gate nothing. acpx stays on
    /// `^0.100.0` for that; SwiftACP runs the current adapter and puts such a session in
    /// `default` ("always ask") before handing it out. A caller that wants `auto` sets it
    /// afterwards, as any mode — a reconnect replays a saved mode after this.
    func setLeavesAutoMode(_ leaves: Bool) {
        leavesAutoMode = leaves
    }

    /// `reply` — a `session/new`, `session/load` or `session/resume` answer — with the
    /// session moved from `auto` to `default` when ``setLeavesAutoMode(_:)`` asks for it:
    /// through the `mode` config option when the agent lists one, whose answer then stands
    /// for the reply's options, else `session/set_mode`. A session in any other mode, or an
    /// agent offering no `default`, is left as it is; a switch the agent refuses fails the
    /// open, since the session would run unguarded.
    func leavingAutoMode<Reply: SessionModeReply>(_ reply: Reply, sessionId: SessionId) async throws -> Reply {
        guard leavesAutoMode else { return reply }
        var reply = reply
        let options = reply.rawConfigOptions?.arrayValue ?? []
        let modeIndex = options.firstIndex { option in
            if case .object(let fields) = option { return fields["category"] == .string("mode") }
            return false
        }
        let modeOption: [String: JSONValue]? = modeIndex.flatMap { index in
            if case .object(let fields) = options[index] { return fields }
            return nil
        }
        let current: String? = {
            if case .string(let value)? = modeOption?["currentValue"] { return value }
            return reply.modes?.currentModeId
        }()
        guard current == Self.autoMode else { return reply }

        if let modeIndex, var modeOption, case .string(let configId)? = modeOption["id"],
            Self.offers(Self.defaultMode, modeOption) {
            let answer = try await setConfigOption(
                SetSessionConfigOptionRequest(sessionId: sessionId, configId: configId, value: Self.defaultMode))
            if let fresh = answer.rawConfigOptions {
                reply.rawConfigOptions = fresh
                reply.configOptionsAsSent = answer.configOptionsAsSent
            } else {
                modeOption["currentValue"] = .string(Self.defaultMode)
                var updated = options
                updated[modeIndex] = .object(modeOption)
                reply.rawConfigOptions = .array(updated)
                reply.configOptionsAsSent = nil
            }
        } else if reply.modes?.availableModes.contains(where: { $0.id == Self.defaultMode }) == true {
            try await setMode(SetSessionModeRequest(sessionId: sessionId, modeId: Self.defaultMode))
        } else {
            return reply
        }
        reply.modes?.currentModeId = Self.defaultMode
        return reply
    }

    private static let autoMode = "auto"
    private static let defaultMode = "default"

    /// Whether a select config option offers `value` among its choices, grouped or not.
    private static func offers(_ value: String, _ option: [String: JSONValue]) -> Bool {
        guard case .array(let entries)? = option["options"] else { return false }
        return entries.contains { entry in
            guard case .object(let fields) = entry else { return false }
            if case .array(let choices)? = fields["options"] {
                return choices.contains { choice in
                    if case .object(let choiceFields) = choice { return choiceFields["value"] == .string(value) }
                    return false
                }
            }
            return fields["value"] == .string(value)
        }
    }
}

/// A reply that opens a session: its modes and config options, as the agent sent them.
protocol SessionModeReply: ConfigOptionsReply {
    var modes: SessionModeState? { get set }
    var rawConfigOptions: JSONValue? { get set }
}

extension NewSessionResponse: SessionModeReply {}
extension LoadSessionResponse: SessionModeReply {}
