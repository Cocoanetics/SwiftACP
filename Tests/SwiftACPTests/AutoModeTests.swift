@testable import SwiftACP
import Foundation
import JSONFoundation
import Testing

/// Claude's adapter, from claude-agent-acp 0.101.0, opens a session in Claude Code's `auto`
/// mode, where Claude's classifier approves its tool calls and the client is asked nothing.
/// The connection switches such a session to `default` (issue #365), so `deny-all` and
/// `approve-reads` still gate Claude's tool calls.
@Suite(.timeLimit(.minutes(1)))
struct AutoModeTests {
    /// The agent's session mode, and the mode controls it was sent.
    actor ModeState {
        var mode: String
        var controls: [String] = []
        init(mode: String) { self.mode = mode }
        func set(_ mode: String, by control: String) {
            self.mode = mode
            controls.append("\(control):\(mode)")
        }
    }

    /// An agent shaped like claude-agent-acp 0.118.1: its mode is both `modes` and a `mode`
    /// config option (or only `modes`, without `configOption`), and in `auto` it edits a
    /// file without asking — otherwise it asks first.
    struct ClaudeLikeAgent: ACPAgentHandler {
        let state: ModeState
        var configOption = true
        /// Refuse every mode control, as an agent failing the switch would.
        var refusesControls = false

        func initialize(_ request: InitializeRequest) async -> InitializeResponse {
            InitializeResponse(
                agentCapabilities: AgentCapabilities(sessionCapabilities: SessionCapabilities(close: .object([:]))),
                agentInfo: Implementation(name: "claude-like", version: "0.118.1"))
        }

        func newSession(_ request: NewSessionRequest) async throws -> NewSessionResponse {
            let mode = await state.mode
            return NewSessionResponse(
                sessionId: "claude-session", modes: Self.modes(mode),
                configOptions: configOption ? [Self.modeOption(mode)] : nil)
        }

        func loadSession(_ request: LoadSessionRequest, session: ACPServerSession) async throws
            -> LoadSessionResponse {
            let mode = await state.mode
            return LoadSessionResponse(
                modes: Self.modes(mode), configOptions: configOption ? [Self.modeOption(mode)] : nil)
        }

        func setMode(_ request: SetSessionModeRequest, session: ACPServerSession) async throws {
            if refusesControls { throw JSONRPCErrorBody(code: -32603, message: "refused") }
            await state.set(request.modeId, by: "set_mode")
        }

        func setConfigOption(
            _ request: SetSessionConfigOptionRequest, session: ACPServerSession
        ) async throws -> SetSessionConfigOptionResponse {
            if refusesControls { throw JSONRPCErrorBody(code: -32603, message: "refused") }
            await state.set(request.value, by: "set_config_option:\(request.configId)")
            return SetSessionConfigOptionResponse(configOptions: [Self.modeOption(request.value)])
        }

        func prompt(_ request: PromptRequest, session: ACPServerSession) async throws -> PromptResponse {
            guard await state.mode != "auto" else {
                await session.sendText("edited")
                return PromptResponse(stopReason: .endTurn)
            }
            let response = try await session.requestPermission(
                toolCall: ToolCallUpdate(toolCallId: "t1", title: "Edit notes.txt", kind: .edit),
                options: [
                    PermissionOption(optionId: "allow", name: "Allow", kind: .allowOnce),
                    PermissionOption(optionId: "reject", name: "Reject", kind: .rejectOnce)
                ])
            if case .selected("allow") = response.outcome { await session.sendText("edited") } else {
                await session.sendText("refused")
            }
            return PromptResponse(stopReason: .endTurn)
        }

        static func modes(_ current: String) -> SessionModeState {
            SessionModeState(
                currentModeId: current,
                availableModes: ["default", "acceptEdits", "plan", "auto", "bypassPermissions"]
                    .map { SessionMode(id: $0, name: $0) })
        }

        static func modeOption(_ current: String) -> JSONValue {
            .object([
                "id": .string("mode"), "name": .string("Mode"), "category": .string("mode"),
                "type": .string("select"), "currentValue": .string(current),
                "options": .array(["default", "acceptEdits", "plan", "auto", "bypassPermissions"].map {
                    .object(["value": .string($0), "name": .string($0)])
                })
            ])
        }
    }

    struct Run {
        var opened: NewSessionResponse
        var reply: String
        var stats: PermissionStats
    }

    /// One turn of `agent` under `permission`, over a connection that leaves `auto` or not.
    func run(
        _ agent: ClaudeLikeAgent, permission: PermissionPolicy, leavesAutoMode: Bool = true
    ) async throws -> Run {
        let (clientTransport, serverTransport) = LoopbackTransport.pair()
        let server = ACPAgentServer(handler: agent, transport: serverTransport)
        let serverTask = Task { try await server.run() }
        let client = ACPAgentConnection(
            transport: clientTransport, handlers: .standard(permission: permission, terminal: .none))
        await client.setLeavesAutoMode(leavesAutoMode)
        await client.start()
        _ = try await client.initialize(capabilities: .headlessController, clientInfo: .acpx)
        let opened = try await client.newSession(NewSessionRequest(cwd: NSTemporaryDirectory()))

        let (subscriptionId, stream) = await client.makeEventSubscription()
        let consumer = Task { () -> String in
            var reply = ""
            for await event in stream {
                if case .update(let note) = event, case .agentMessageChunk(let block) = note.update {
                    reply += block.text ?? ""
                }
            }
            return reply
        }
        _ = try await client.prompt(PromptRequest(sessionId: opened.sessionId, prompt: [.text("edit")]))
        await client.endSubscription(subscriptionId)
        let reply = await consumer.value
        let stats = await client.permissionStats(for: opened.sessionId)
        await client.close()
        serverTask.cancel()
        return Run(opened: opened, reply: reply, stats: stats)
    }

    /// The reply's `mode` config option's current value.
    static func modeValue(_ response: NewSessionResponse) -> JSONValue? {
        response.configOptions?.first?["currentValue"]
    }

    @Test func autoAsksNothingSoThePolicyGatesNothing() async throws {
        let state = ModeState(mode: "auto")
        let run = try await run(ClaudeLikeAgent(state: state), permission: .denyAll, leavesAutoMode: false)
        #expect(run.reply == "edited")
        #expect(run.stats == PermissionStats())
        #expect(await state.controls.isEmpty)
    }

    @Test func denyAllStillRefusesClaudesToolCalls() async throws {
        let state = ModeState(mode: "auto")
        let run = try await run(ClaudeLikeAgent(state: state), permission: .denyAll)
        #expect(await state.controls == ["set_config_option:mode:default"])
        #expect(run.opened.modes?.currentModeId == "default")
        #expect(Self.modeValue(run.opened) == .string("default"))
        #expect(run.reply == "refused")
        #expect(run.stats.requested == 1)
        #expect(run.stats.denied == 1)
    }

    @Test func approveReadsStillRefusesClaudesEdits() async throws {
        let state = ModeState(mode: "auto")
        let run = try await run(ClaudeLikeAgent(state: state), permission: .approveReads)
        #expect(run.reply == "refused")
        #expect(run.stats.denied == 1)
    }

    @Test func approveAllStillApproves() async throws {
        let run = try await run(ClaudeLikeAgent(state: ModeState(mode: "auto")), permission: .approveAll)
        #expect(run.reply == "edited")
        #expect(run.stats.approved == 1)
    }

    /// Without a `mode` config option the session is switched with `session/set_mode`.
    @Test func withoutAModeOptionTheModeIsSet() async throws {
        let state = ModeState(mode: "auto")
        let run = try await run(ClaudeLikeAgent(state: state, configOption: false), permission: .denyAll)
        #expect(await state.controls == ["set_mode:default"])
        #expect(run.opened.modes?.currentModeId == "default")
        #expect(run.reply == "refused")
    }

    /// A session in any other mode — one Claude's settings chose — is left in it.
    @Test func anotherModeIsLeftAsItIs() async throws {
        let state = ModeState(mode: "acceptEdits")
        let run = try await run(ClaudeLikeAgent(state: state), permission: .denyAll)
        #expect(await state.controls.isEmpty)
        #expect(run.opened.modes?.currentModeId == "acceptEdits")
    }

    /// A connection to an agent that leaves `auto`, initialized, and the lines it exchanged.
    struct Connected {
        var client: ACPAgentConnection
        var server: Task<Void, Error>
        var lines: WireLines

        func close() async {
            await client.close()
            server.cancel()
        }
    }

    func connect(_ agent: ClaudeLikeAgent) async throws -> Connected {
        let (clientTransport, serverTransport) = LoopbackTransport.pair()
        let server = ACPAgentServer(handler: agent, transport: serverTransport)
        let serverTask = Task { try await server.run() }
        let client = ACPAgentConnection(transport: clientTransport, handlers: .standard(permission: .denyAll))
        let lines = WireLines()
        await client.setWireObserver { lines.append($0) }
        await client.setLeavesAutoMode(true)
        await client.start()
        _ = try await client.initialize(capabilities: .headlessController, clientInfo: .acpx)
        return Connected(client: client, server: serverTask, lines: lines)
    }

    /// The lines on the wire, both ways.
    final class WireLines: @unchecked Sendable {
        private let lock = NSLock()
        private var lines: [String] = []
        func append(_ line: String) { lock.withLock { lines.append(line) } }
        var all: [String] { lock.withLock { lines } }
    }

    /// A loaded session keeps the mode it comes back in: `auto` there is one a caller chose,
    /// which the reconnect does not replay onto a loaded session.
    @Test func aLoadedSessionKeepsItsMode() async throws {
        let state = ModeState(mode: "auto")
        let connected = try await connect(ClaudeLikeAgent(state: state))
        let loaded = try await connected.client.loadSession(
            LoadSessionRequest(sessionId: "claude-session", cwd: NSTemporaryDirectory()))
        #expect(await state.controls.isEmpty)
        #expect(loaded.modes?.currentModeId == "auto")
        await connected.close()
    }

    /// A new session the agent will not take out of `auto` is not handed out: its creation
    /// fails, its root goes, and the agent is asked to close it.
    @Test func aRefusedSwitchAbandonsTheSession() async throws {
        let state = ModeState(mode: "auto")
        let connected = try await connect(ClaudeLikeAgent(state: state, refusesControls: true))
        await #expect(throws: (any Error).self) {
            try await connected.client.newSession(NewSessionRequest(cwd: NSTemporaryDirectory()))
        }
        #expect(await connected.client.sessionRoots["claude-session"] == nil)
        #expect(connected.lines.all.contains {
            $0.contains("\"method\":\"session/close\"") && $0.contains("claude-session")
        })
        await connected.close()
    }

    /// Only Claude's adapter is switched.
    @Test func onlyClaudesAdapterLeavesAuto() async {
        func plan(_ executable: String, _ arguments: [String]) async -> Bool {
            var spec = ProcessLaunch(executable: executable, arguments: arguments)
            return await AgentLaunchCompat.Plan(
                &spec, limits: nil, clientInfo: .acpx, capabilities: .headlessController, callerEnvironment: [:],
                probe: { _, _, _ in nil }).leavesAutoMode
        }
        #expect(await plan("npx", ["-y", "@agentclientprotocol/claude-agent-acp@^0.119.2"]))
        #expect(await plan("/usr/local/bin/claude-agent-acp", []))
        #expect(!(await plan("npx", ["-y", "@agentclientprotocol/codex-acp@^2.16.1"])))
    }
}
