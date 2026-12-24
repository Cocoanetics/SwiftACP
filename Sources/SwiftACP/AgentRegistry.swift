import Foundation
import JSONRPCWire

/// Known ACP agents and how to launch them.
///
/// Each entry is a shell-style command line for the agent's ACP adapter. The
/// built-in coding agents (Claude Code, Codex) ship as npm packages run through
/// `npx`; if their adapter binary is already on `PATH` we prefer it to avoid the
/// npx resolution step. Ported from acpx's `agent-registry.ts`.
public enum AgentRegistry {
    /// Pinned adapter package ranges, mirroring upstream acpx's
    /// `ACP_ADAPTER_PACKAGE_RANGES` (v0.19.4) where upstream has caught up to the
    /// adapter's latest major/minor line.
    ///
    /// Changing a range changes the built-in command saved in session records: add the
    /// previous command to `BuiltInCommandMigration.legacyCommands` (ACPXCore), or the
    /// sessions saved under it drop out of the agent's scope (openclaw/acpx#838).
    ///
    /// `codex` and `claude` are pinned ahead of acpx deliberately (acpx pins `^2.14.1` /
    /// `^0.100.0`): `^2.16.1` came with issue #365 (after `^2.2.2` for GPT 6.1 in issue
    /// #317), and `^0.119.2` is the first claude-agent-acp line whose Claude Code (2.1.355)
    /// knows Opus 5.6 and Sonnet 5.6: `opus` and `sonnet` mean those now, and both start at
    /// medium effort unless the client sets another. For a plain ACP client — one
    /// without the `_meta.jetbrains.air` AIR capability, whose exact diff/git patches,
    /// `rawInput`-only tool input and subagent reporting stay opt-in — their changelogs since
    /// then come to:
    /// - claude-agent-acp 0.101.0 starts a new session in Claude Code's `auto` mode, where
    ///   Claude's own classifier approves tool calls and no `session/request_permission` is
    ///   sent; acpx stays below 0.101 for it. ``ACPAgent`` switches a new session to `default`
    ///   (``ACPAgentConnection/setLeavesAutoMode(_:)``), so `deny-all` and `approve-reads`
    ///   still gate Claude; a caller may set `auto` afterwards, and a loaded session keeps it.
    /// - claude-agent-acp adds config options — `ultracode` (0.97.0); `fast` moves to the
    ///   `speed` category and the options are ordered model, effort, fast, ultracode, mode
    ///   (0.109.0) — and drops the plan-approval "clear context" permission options
    ///   (0.117.1). EnterPlanMode tool calls report `kind: switch_mode` (0.99.0); a Write
    ///   approval's diff carries the old text (0.118.1); a load replays the history from
    ///   before each compaction too (0.106.0). Narration between tool calls is part of the
    ///   reply (0.119.0, live again in 0.119.2), and a loaded session keeps its model (0.119.2).
    /// - codex-acp 2.16.0 rejects a prompt the provider failed with `-32603` and
    ///   `data.codexErrorInfo` instead of ending it `end_turn`, and makes `fast-mode` a
    ///   `speed` select of `off`/`fast`/`ultrafast`: a saved `on` is no longer offered, and
    ///   the reconnect replay skips it (``ReconnectReplay``, ACPXCore). 2.16.1 sends the
    ///   shell-wrapped command as a `tool_call`'s `rawInput.command`.
    /// - Both send the standard `auth/status_update` notification beside their own and
    ///   advertise more `sessionCapabilities` (`options`, `status`, `title`); the new
    ///   `session/update` kinds (`cursor_update`, `session_rewound`, `plan_removed`, …) are
    ///   gated on capabilities this client does not declare. Tool calls keep the ACP merge
    ///   semantics (an omitted field means "unchanged", not "cleared") that
    ///   `ConversationModel.applyToolCall` (ACPXCore) implements. `codex` was
    /// pinned ahead of acpx once before too: at the 0.11.0 port baseline acpx still
    /// pinned `^0.0.44`, whose bundled `@openai/codex` (0.128.0) fails `initialize` with
    /// an opaque "Codex process has exited with code 1" because macOS XProtect (def 5347)
    /// quarantines that build as a false positive (issue #11 / openclaw/acpx#434); the
    /// ``launch(for:cwd:environment:inheritStderr:overrides:)`` `CODEX_PATH` fallback
    /// covers a flagged bundle independently whenever a system `codex` is installed.
    public enum PackageRange {
        public static let claude = "^0.119.2"
        public static let codex = "^2.16.1"
        public static let mux = "^0.28.0"
        public static let pi = "^0.0.33"
    }

    /// agent name → launch command line, in registry declaration order — the
    /// same order acpx lists them under `Commands:` in `--help`. Swift's
    /// `Dictionary` is unordered, so the ordered array is the source of truth and
    /// ``builtIn`` is derived from it. Mirrors acpx's `AGENT_REGISTRY`.
    public static let ordered: [(name: String, command: String)] = [
        ("pi", "npx pi-acp@\(PackageRange.pi)"),
        ("openclaw", "openclaw acp"),
        ("codex", "npx -y @agentclientprotocol/codex-acp@\(PackageRange.codex)"),
        ("claude", "npx -y @agentclientprotocol/claude-agent-acp@\(PackageRange.claude)"),
        ("gemini", "gemini --acp"),
        ("cursor", "cursor-agent acp"),
        ("copilot", "copilot --acp --stdio"),
        // Its interaction questions are cancelled rather than answered — see
        // ``AntigravityCompat``.
        ("antigravity", antigravityCommand),
        ("devin", "devin acp"),
        ("droid", "droid exec --output-format acp"),
        ("fast-agent", "uvx fast-agent-mcp acp"),
        ("fx", "fx acp"),
        ("grok-build", "grok agent stdio"),
        ("iflow", "iflow --experimental-acp"),
        ("junie", "junie --acp=true"),
        ("kilocode", "npx -y @kilocode/cli acp"),
        ("kimi", "kimi acp"),
        ("kiro", "kiro-cli-chat acp"),
        ("mcode", "mcode acp"),
        ("mux", "npx -y mux@\(PackageRange.mux) acp"),
        ("opencode", "npx -y opencode-ai acp"),
        ("pool", "pool acp"),
        ("qoder", "qodercli --acp"),
        ("qwen", "qwen --acp"),
        ("trae", "traecli acp serve"),
        ("zeroclaw", "zeroclaw acp")
    ]

    /// Antigravity ships a different entrypoint per platform, so the registry resolves
    /// it the way upstream's `process.platform` switch does: an `.exe` on Windows, and
    /// on Linux the `.par` plus the `--uid=` argument its launcher requires. The spawn
    /// client builds for all three desktop platforms, so this cannot be a macOS literal.
    private static let antigravityCommand: String = {
        #if os(Windows)
        return "agy_acp_server.exe"
        #elseif os(Linux)
        return "agy_acp_server.par --uid="
        #else
        return "agy_acp_server.par"
        #endif
    }()

    /// agent name → launch command line (unordered lookup view of ``ordered``).
    public static let builtIn: [String: String] =
        Dictionary(uniqueKeysWithValues: ordered.map { ($0.name, $0.command) })

    /// Agent name aliases resolved before lookup. Mirrors acpx's `AGENT_ALIASES`.
    public static let aliases: [String: String] = [
        "factory-droid": "droid", "factorydroid": "droid"
    ]

    /// Built-in agent names in registry order (for `--help` and listings).
    public static var orderedNames: [String] { ordered.map(\.name) }

    /// Direct adapter binary names, tried on `PATH` before the npx fallback.
    private static let preferredBinaries: [String: String] = [
        "claude": "claude-agent-acp",
        "codex": "codex-acp"
    ]

    public static let defaultAgent = "codex"

    public static func normalize(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).lowercased()
    }

    public static var availableNames: [String] {
        orderedNames
    }

    /// The command line for an agent, honouring user overrides and built-in
    /// aliases. Returns `nil` for an unknown name with no override (caller may
    /// treat it as a literal command).
    public static func command(for name: String, overrides: [String: String] = [:]) -> String? {
        let key = normalize(name)
        if let override = overrides[key], !override.isEmpty { return override }
        if let direct = builtIn[key] { return direct }
        if let alias = aliases[key] { return builtIn[alias] }
        return nil
    }

    /// A built-in agent's argv — acpx's `resolveAgentArgv` — by name or alias; `nil` for
    /// any other name.
    public static func argv(for name: String) -> [String]? {
        let key = normalize(name)
        return (builtIn[key] ?? aliases[key].flatMap { builtIn[$0] }).map(splitCommandLine)
    }

    /// Resolve a runnable launch spec for the given agent.
    ///
    /// - With `argv` — a config agent's `argv`, or one a session recorded — launch
    ///   exactly that: acpx spawns an agent it has an argv for without re-splitting it.
    /// - If a preferred adapter binary is installed, launch it directly.
    /// - Otherwise split the registry command line into executable + arguments.
    /// - An unknown name with no override is treated as a literal command line.
    ///
    /// Throws ``CommandLineError`` for a command line acpx refuses to split.
    public static func launch(
        for name: String,
        argv: [String]? = nil,
        cwd: String? = nil,
        environment: [String: String]? = nil,
        inheritStderr: Bool = true,
        overrides: [String: String] = [:],
        locate: (String) -> String? = { which($0) }
    ) throws -> ProcessLaunch {
        let key = normalize(name)
        // codex-acp only reaches a system codex through `CODEX_PATH`; when the
        // caller hasn't set one, point it at a `codex` on the child's `PATH` (see
        // ``injectingCodexPath(environment:resolveCodex:)``). Gated on the codex
        // key, and the helper only scans when `CODEX_PATH` is absent, so no other
        // launch pays for the `PATH` scan.
        let environment =
            key == "codex" ? injectingCodexPath(environment: environment) : environment

        // An explicit argv is launched as given, even for a built-in name whose adapter
        // binary is installed.
        if argv == nil, let binary = preferredBinaries[key], let path = locate(binary) {
            return ProcessLaunch(
                executable: path, arguments: [], environment: environment,
                workingDirectory: cwd, inheritStderr: inheritStderr)
        }

        let tokens = try argv.map(commandParts) ?? commandLineParts(command(for: key, overrides: overrides) ?? name)
        return ProcessLaunch(
            executable: tokens[0], arguments: Array(tokens.dropFirst()), environment: environment,
            workingDirectory: cwd, inheritStderr: inheritStderr)
    }

    /// Point the codex adapter at a system `codex` when the caller hasn't.
    ///
    /// `codex-acp` spawns its *bundled* `@openai/codex` unless `CODEX_PATH` is
    /// set, and its ACP-server path never searches `PATH` itself (only its
    /// `login` subcommand does). The bundled build can lag the installed codex
    /// and — under macOS XProtect def 5347 — has been quarantined as a false
    /// positive, so `initialize` dies with an opaque "Codex process has exited
    /// with code 1". When `CODEX_PATH` isn't already set and a `codex` is found,
    /// point the adapter at it; an explicit `CODEX_PATH` (including one
    /// deliberately pointing at the bundled build) always wins and short-circuits
    /// the lookup entirely — so a configured launch never pays for a `PATH` scan.
    ///
    /// `resolveCodex` locates a `codex` given the `PATH` the child will run with
    /// (not the parent's, which can differ for a caller-supplied environment); it
    /// defaults to a `PATH` scan and is injectable so the wiring can be tested
    /// without touching the filesystem. A non-`nil` environment is a *full
    /// replacement* for the child (see `ProcessLaunch`), so a `nil` (inherit)
    /// environment is only materialized when a key is actually added — the
    /// unchanged cases return the original, preserving inherit semantics. See
    /// issue #11 / openclaw/acpx#434.
    public static func injectingCodexPath(
        environment: [String: String]?,
        resolveCodex: (_ searchPath: String?) -> String? = { which("codex", in: $0) }
    ) -> [String: String]? {
        let resolved = environment ?? ProcessInfo.processInfo.environment
        guard variable("CODEX_PATH", in: resolved) == nil else { return environment }
        guard let codex = resolveCodex(variable("PATH", in: resolved)) else { return environment }
        var augmented = resolved
        augmented["CODEX_PATH"] = codex
        return augmented
    }

    /// A variable of `environment`: on Windows, where their names have no case, in any case.
    private static func variable(_ name: String, in environment: [String: String]) -> String? {
        #if os(Windows)
        WindowsSpawnCommand.value(of: name, in: environment)
        #else
        environment[name]
        #endif
    }

    /// A command line acpx refuses to split (its `Invalid --agent command: …`).
    public struct CommandLineError: Error, LocalizedError, Equatable, Sendable {
        public let message: String
        public var errorDescription: String? { message }
        public init(message: String) { self.message = message }
    }

    /// acpx's `splitCommandLine`: words split on JavaScript whitespace; single and
    /// double quotes group; a backslash escapes the next character except inside
    /// single quotes, and a trailing one stays. An unterminated quote or an empty
    /// command is refused.
    public static func commandLineParts(_ commandLine: String) throws -> [String] {
        var parts: [String] = []
        var current = ""
        var quote: Unicode.Scalar?
        var escaping = false
        var hasPart = false
        func flush() {
            guard hasPart else { return }
            parts.append(current)
            current = ""
            hasPart = false
        }
        for scalar in commandLine.unicodeScalars {
            if escaping {
                current.unicodeScalars.append(scalar)
                escaping = false
                hasPart = true
            } else if scalar == "\\", quote != "'" {
                escaping = true
            } else if let open = quote {
                if scalar == open { quote = nil } else { current.unicodeScalars.append(scalar) }
            } else if scalar == "'" || scalar == "\"" {
                quote = scalar
                hasPart = true
            } else if javaScriptWhitespace.contains(scalar) {
                flush()
            } else {
                current.unicodeScalars.append(scalar)
                hasPart = true
            }
        }
        if escaping {
            current += "\\"
            hasPart = true
        }
        if quote != nil { throw CommandLineError(message: "Invalid --agent command: unterminated quote") }
        flush()
        return try commandParts(parts)
    }

    /// acpx's `toCommandParts`: the executable must not be empty.
    public static func commandParts(_ argv: [String]) throws -> [String] {
        guard let executable = argv.first, !executable.isEmpty else {
            throw CommandLineError(message: "Invalid --agent command: empty command")
        }
        return argv
    }

    /// ``commandLineParts(_:)`` for reading a command's shape: a command line it
    /// refuses has no words.
    public static func splitCommandLine(_ commandLine: String) -> [String] {
        (try? commandLineParts(commandLine)) ?? []
    }

    /// JavaScript's `\s`: its whitespace and line terminators.
    private static let javaScriptWhitespace = CharacterSet(
        charactersIn: "\t\n\u{0B}\u{0C}\r \u{A0}\u{1680}\u{2028}\u{2029}\u{202F}\u{205F}\u{3000}\u{FEFF}"
    ).union(CharacterSet(charactersIn: "\u{2000}"..."\u{200A}"))

    /// Locate an executable by name on a `PATH`.
    ///
    /// `searchPath` defaults to this process's `PATH`; pass the `PATH` of the
    /// environment a child will actually run with when they can differ (e.g. the
    /// codex lookup searches the spawned agent's `PATH`, not the parent's).
    ///
    /// On Windows it is acpx's `resolveInstalledExecutable` there: `PATH` and `PATHEXT` read in
    /// any case, each extension tried in each directory, the file found made absolute (#272).
    public static func which(_ command: String, in searchPath: String? = nil) -> String? {
        #if os(Windows)
        var environment = ProcessInfo.processInfo.environment
        if let searchPath {
            environment = environment.filter { $0.key.uppercased() != "PATH" }
            environment["PATH"] = searchPath
        }
        return WindowsSpawnCommand.installedExecutable(
            command, environment: environment, fileSystem: .local,
            processDirectory: FileManager.default.currentDirectoryPath)
        #else
        let path = searchPath ?? ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        for directory in path.split(separator: ":") {
            let candidate = "\(directory)/\(command)"
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
        #endif
    }
}
